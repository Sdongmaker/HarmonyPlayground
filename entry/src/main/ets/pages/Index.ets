import connection from '@ohos.net.connection';
import socket from '@ohos.net.socket';
import { DiagnosticRecord, DrawerItem, DeviceItem, HealthScore, NavTab, NetworkSnapshot, SettingItem, ToolItem } from '../models/AppModels';
import { BandwidthProbeProgress, BandwidthProbeResult, LanDeviceResult, LatencyTarget, PortDefinition } from '../models/NetworkToolModels';
import { AppColors } from '../theme/AppTheme';
import { InfoPill } from '../components/InfoPill';
import { ScoreCard } from '../components/ScoreCard';
import { SectionHeader } from '../components/SectionHeader';
import { ToolCard } from '../components/ToolCard';
import { HttpProbeService } from '../services/HttpProbeService';
import { LanScanService, ScanProgress } from '../services/LanScanService';
import { findLatencyTargetByHost, formatLatencyTargetLabel, getDefaultHealthTarget, getHealthTargets } from '../services/LatencyTargetCatalog';
import { NetworkChangeEvent, NetworkChangeService } from '../services/NetworkChangeService';
import { NetworkInfoService } from '../services/NetworkInfoService';

const SPEED_TEST_NODE_NAME = 'Cloudflare Speed';
const SPEED_TEST_DOWNLOAD_BYTES = 4 * 1024 * 1024;
const SPEED_TEST_UPLOAD_BYTES = 1024 * 1024;
const SPEED_TEST_DURATION_MS = 10000;
const SPEED_TEST_DOWNLOAD_URL = `https://speed.cloudflare.com/__down?bytes=${SPEED_TEST_DOWNLOAD_BYTES}`;
const SPEED_TEST_UPLOAD_URL = 'https://speed.cloudflare.com/__up';
const LIVE_SPEED_SAMPLE_WINDOW = 5;
const RUN_STATE_IDLE = 'idle';
const RUN_STATE_CHECKING = 'running';
const RUN_STATE_SUCCESS = 'success';
const RUN_STATE_ERROR = 'error';
const RUN_STATE_LIMITED = 'limited';
const RUN_STATE_PARTIAL = 'partial';
const RUN_STATE_CANCELLED = 'cancelled';
const RUN_STATE_NO_WIFI = 'defaultNetwork';
const DEVICE_EVIDENCE_BOUNDARY = '只展示系统网络快照、默认路由或 TCP 开放端口等真实证据，不使用模拟设备。';
const DEVICE_EMPTY_REASON = '暂无真实设备证据。可能原因：防火墙拦截端口探测、AP 隔离/VLAN 隔离、网络或 Wi-Fi/位置权限未授权、模拟器 NAT 无法访问真实局域网。';

function parseIPv4(value: string): Array<number> {
  const parts = value.split('.');
  if (parts.length !== 4) {
    return [];
  }
  const result: Array<number> = [];
  parts.forEach((part: string) => {
    const segment = Number(part);
    if (!Number.isInteger(segment) || segment < 0 || segment > 255) {
      return;
    }
    result.push(segment);
  });
  return result.length === 4 ? result : [];
}

function makeDnsQuery(host: string): ArrayBuffer {
  const labels = host.split('.');
  const size = 12 + host.length + 2 + 4;
  const buffer = new ArrayBuffer(size);
  const view = new Uint8Array(buffer);
  view[0] = 0x12;
  view[1] = 0x34;
  view[2] = 0x01;
  view[5] = 0x01;
  let offset = 12;
  labels.forEach((label: string) => {
    view[offset] = label.length;
    offset++;
    for (let index = 0; index < label.length; index++) {
      view[offset] = label.charCodeAt(index);
      offset++;
    }
  });
  view[offset] = 0x00;
  offset++;
  view[offset + 1] = 0x01;
  view[offset + 3] = 0x01;
  return buffer;
}

@Entry
@Component
struct Index {
  @State activeTab: number = 0;
  @State drawerOpen: boolean = false;
  @State settingOpen: boolean = false;
  @State checkState: string = RUN_STATE_IDLE;
  @State httpTarget: string = getDefaultHealthTarget().host;
  @State tcpPort: number = 443;
  @State autoScanTime: string = '5秒';
  @State roamVibrate: boolean = false;
  @State statusMessage: string = '准备读取当前网络状态';
  @State toolRunning: boolean = false;
  @State toolResultTitle: string = '等待选择工具';
  @State toolResultDetail: string = '点击任意可用工具后，会在这里显示检测结果。';
  @State toolResultStatus: string = '未开始';
  @State initialSnapshotLoading: boolean = true;
  @State snapshot: NetworkSnapshot = new NetworkSnapshot();
  @State networkTitle: string = '当前网络';
  @State networkCaption: string = '正在读取当前网络状态';
  @State networkRssiLabel: string = '--';
  @State networkBandLabel: string = '频段未返回';
  @State networkSignalLabel: string = '信号未返回';
  @State networkSignalLevel: number = 0;
  @State networkIpLabel: string = '系统未返回';
  @State networkGatewayLabel: string = '系统未返回';
  @State networkDnsLabel: string = '系统未返回';
  @State networkIpv6Label: string = '系统未返回';
  @State networkInterfaceLabel: string = '系统未返回';
  @State networkUpdatedLabel: string = '未刷新';
  @State networkNoticeLabel: string = '';
  @State score: HealthScore = new HealthScore();
  @State history: Array<DiagnosticRecord> = [];
  @State liveDownloadMbps: number = 0;
  @State liveUploadMbps: number = 0;
  @State liveDownloadBytes: number = 0;
  @State liveUploadBytes: number = 0;
  @State speedProgress: number = 0;
  @State liveElapsedMs: number = 0;
  @State speedPhase: string = 'idle';
  @State testingTick: number = 0;
  @State devices: Array<DeviceItem> = [];
  @State devicesRefreshing: boolean = false;
  @State deviceRefreshMessage: string = '点击刷新，只显示真实识别到的设备';
  @State deviceEmptyReason: string = DEVICE_EMPTY_REASON;
  @State diagnosticLogTitle: string = '启动诊断';
  @State diagnosticLogDetail: string = '正在等待网络快照。';
  @State diagnosticLogStatus: string = '未开始';
  private initialSnapshotTimerId: number = -1;
  private snapshotDisplayTimerId: number = -1;
  private testingTimerId: number = -1;
  private speedTestRunId: number = 0;
  private speedTestCancelRequested: boolean = false;
  private liveDownloadSpeedSamples: Array<number> = [];
  private liveUploadSpeedSamples: Array<number> = [];
  private pageActive: boolean = false;
  private networkSnapshotRequestId: number = 0;
  private networkChangeService: NetworkChangeService = new NetworkChangeService();

  private tabs: Array<NavTab> = [
    new NavTab('健康', '⌁'),
    new NavTab('网络工具', '▦'),
    new NavTab('设备', '◎'),
    new NavTab('我的', '◌')
  ];

  private healthTargets: Array<LatencyTarget> = getHealthTargets();

  private toolEntries: Array<ToolItem> = [
    new ToolItem('Ping', '连通性延迟', '◎', '#1E88E5', true, 'pages/tools/PingToolPage'),
    new ToolItem('Traceroute', '路由追踪', '⌁', '#9C27B0', true, 'pages/tools/TracerouteToolPage'),
    new ToolItem('DNS', '解析测试', '▤', '#2E8CA0', true, 'pages/tools/DnsToolPage'),
    new ToolItem('TCP', '端口连通', '⇄', '#F28C2B', true, 'pages/tools/TcpToolPage'),
    new ToolItem('UDP', '报文探测', '✈', '#30C75A', true, 'pages/tools/UdpToolPage'),
    new ToolItem('局域网扫描', '发现同网设备', '▭', '#5C6BE8', true, 'pages/tools/LanScanToolPage'),
    new ToolItem('摄像头检测', '识别摄像设备', '■', '#D93CEC', true, 'pages/tools/CameraDetectToolPage'),
    new ToolItem('NetBIOS 扫描', '主机名发现', '⌁', '#6370EA', true, 'pages/tools/NetBiosToolPage'),
    new ToolItem('HTTP', '请求耗时测试', '◎', '#20BFC6', true, 'pages/tools/HttpGetToolPage'),
    new ToolItem('连接测试', '网络可达性', '⌁', '#20D6C5', true, 'pages/tools/ConnectionTestToolPage'),
    new ToolItem('延迟测试', '多目标响应', '▥', '#35B957', true, 'pages/tools/LatencyTestToolPage'),
    new ToolItem('本机信息', 'IP 与系统网络', '▯', '#6670D8', true, 'pages/tools/LocalInfoToolPage')
  ];

  private drawerItems: Array<DrawerItem> = [
    new DrawerItem('本地测试记录', '◷'),
    new DrawerItem('数据保存说明', '▤'),
    new DrawerItem('关于', 'i'),
    new DrawerItem('常见问题', '?')
  ];

  aboutToAppear() {
    this.pageActive = true;
    this.prepareInitialNetworkLoadingState();
    this.startNetworkChangeListener();
    this.initialSnapshotTimerId = setTimeout(() => {
      this.initialSnapshotTimerId = -1;
      this.refreshInitialNetworkSnapshot();
    }, 0);
  }

  aboutToDisappear() {
    this.pageActive = false;
    this.networkSnapshotRequestId++;
    this.stopNetworkChangeListener();
    this.cancelHealthCheck(false);
    if (this.initialSnapshotTimerId >= 0) {
      clearTimeout(this.initialSnapshotTimerId);
      this.initialSnapshotTimerId = -1;
    }
    this.clearSnapshotDisplayTimer();
    this.stopTestingTicker();
  }

  async refreshInitialNetworkSnapshot(): Promise<void> {
    const requestId = this.nextNetworkSnapshotRequestId();
    try {
      const initialSnapshot = await this.readNetworkSnapshot();
      if (!this.canApplyNetworkSnapshotRequest(requestId)) {
        return;
      }
      this.initialSnapshotLoading = false;
      this.setNetworkSnapshot(initialSnapshot);
      this.devices = this.buildRealDeviceList(this.snapshot, []);
      this.deviceEmptyReason = this.getDeviceEmptyReason(this.snapshot);
      this.statusMessage = this.snapshot.ip === '--' ? '默认网络信息受限，可点击体检继续检测连通性' : `默认网络 ${this.snapshot.ip} 已就绪`;
      this.deviceRefreshMessage = this.devices.length === 0 ? '未获取到本机或网关证据；刷新只会展示真实扫描结果' : '已读取本机/网关真实证据，点击刷新扫描开放端口主机';
      this.updateDiagnosticLog('启动诊断', this.getSnapshotDiagnosticDetail(this.snapshot), this.snapshot.ip === '--' ? '受限' : '完成');
    } catch (error) {
      if (!this.canApplyNetworkSnapshotRequest(requestId)) {
        return;
      }
      this.initialSnapshotLoading = false;
      const limitedSnapshot = new NetworkSnapshot();
      limitedSnapshot.ssid = '--';
      limitedSnapshot.networkType = '读取失败';
      limitedSnapshot.networkSource = '系统权限或默认网络';
      limitedSnapshot.limitationMessage = '默认网络或 WiFi 信息系统未返回/权限受限，可继续尝试体检测速';
      this.setNetworkSnapshot(limitedSnapshot);
      this.devices = [];
      this.deviceEmptyReason = this.getDeviceEmptyReason(limitedSnapshot);
      this.statusMessage = '网络快照读取失败：系统未返回网络详情，可继续尝试体检测速';
      this.deviceRefreshMessage = '网络快照读取失败；不会展示无证据设备';
      this.updateDiagnosticLog('启动诊断', '默认网络和 WiFi 信息系统未返回/权限受限，未伪造成功状态；测速入口仍可尝试。', '受限');
    }
  }

  build() {
    Stack({ alignContent: Alignment.Start }) {
      Column() {
        this.AppBar()

        if (this.settingOpen) {
          this.SettingsPage()
        } else {
          Scroll() {
            Column({ space: 18 }) {
              if (this.activeTab === 0) {
                this.HealthPage()
              } else if (this.activeTab === 1) {
                this.ToolsPage()
              } else if (this.activeTab === 2) {
                this.DevicesPage()
              } else {
                this.ProfilePage()
              }
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 16, bottom: 24 })
          }
          .layoutWeight(1)

          this.BottomTabs()
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(AppColors.background)

      if (this.drawerOpen) {
        this.DrawerOverlay()
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  AppBar() {
    Row() {
      this.NavIconButton(this.settingOpen ? 'back' : 'menu')

      Text(this.settingOpen ? '设置' : '网络诊断工具')
        .fontSize(19)
        .fontWeight(FontWeight.Medium)
        .fontColor(AppColors.textPrimary)
        .textAlign(TextAlign.Center)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)

      if (!this.settingOpen) {
        this.ProfileButton()
      } else {
        Blank()
          .width(44)
          .height(44)
      }
    }
    .width('100%')
    .height(64)
    .padding({ left: 18, right: 18, top: 10, bottom: 10 })
    .backgroundColor(AppColors.surface)
    .border({ width: { bottom: 0.5 }, color: AppColors.border })
  }

  @Builder
  NavIconButton(kind: string) {
    Row() {
      if (kind === 'back') {
        Text('‹')
          .fontSize(34)
          .fontWeight(FontWeight.Regular)
          .fontColor(AppColors.primary)
          .lineHeight(36)
      } else {
        Column({ space: 5 }) {
          Row()
            .width(18)
            .height(2)
            .backgroundColor(AppColors.primary)
            .borderRadius(1)
          Row()
            .width(18)
            .height(2)
            .backgroundColor(AppColors.primary)
            .borderRadius(1)
          Row()
            .width(18)
            .height(2)
            .backgroundColor(AppColors.primary)
            .borderRadius(1)
        }
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
      }
    }
    .width(44)
    .height(44)
    .justifyContent(FlexAlign.Center)
    .backgroundColor(AppColors.primarySoft)
    .borderRadius(22)
    .onClick(() => {
      if (this.settingOpen) {
        this.settingOpen = false;
      } else {
        this.drawerOpen = true;
      }
    })
  }

  @Builder
  ProfileButton() {
    Row() {
      Column() {
        Row()
          .width(7)
          .height(7)
          .backgroundColor(AppColors.primary)
          .borderRadius(4)
        Row()
          .width(15)
          .height(8)
          .margin({ top: 3 })
          .border({ width: 1.6, color: AppColors.primary })
          .borderRadius(8)
      }
      .width(18)
      .height(24)
      .alignItems(HorizontalAlign.Center)
      .justifyContent(FlexAlign.Center)
    }
    .width(44)
    .height(44)
    .justifyContent(FlexAlign.Center)
    .backgroundColor(AppColors.primarySoft)
    .borderRadius(22)
    .onClick(() => {
      this.activeTab = 3;
    })
  }

  @Builder
  HealthPage() {
    Column({ space: 18 }) {
      this.NetworkHeroCard()
      this.SpeedTestPanel()
      this.SpeedReportCard()
      this.ScoreGrid()
      this.DiagnosisCard()
    }
    .width('100%')
  }

  @Builder
  HealthTargetSelector() {
    Column({ space: 10 }) {
      Row() {
        Column({ space: 3 }) {
          Text('当前测速节点')
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppColors.textPrimary)
          Text(this.getBandwidthTargetLabel())
            .fontSize(12)
            .fontColor(AppColors.textSecondary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Text('真实带宽')
          .fontSize(12)
          .fontColor(AppColors.green)
          .padding({ left: 10, right: 10, top: 5, bottom: 5 })
          .backgroundColor('#E5F7EE')
          .borderRadius(12)
      }
      .width('100%')

      Scroll() {
        Row({ space: 8 }) {
          Text('Cloudflare')
            .fontSize(13)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
            .padding({ left: 12, right: 12, top: 8, bottom: 8 })
            .backgroundColor(AppColors.primary)
            .borderRadius(18)

          Text('下载5秒')
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppColors.textSecondary)
            .padding({ left: 12, right: 12, top: 8, bottom: 8 })
            .backgroundColor('#F2F6F4')
            .borderRadius(18)
            .border({ width: 1, color: '#E1E9E5' })

          Text('上传5秒')
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppColors.textSecondary)
            .padding({ left: 12, right: 12, top: 8, bottom: 8 })
            .backgroundColor('#F2F6F4')
            .borderRadius(18)
            .border({ width: 1, color: '#E1E9E5' })
        }
        .padding({ right: 2 })
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
    }
    .width('100%')
    .padding(16)
    .backgroundColor(AppColors.surface)
    .borderRadius(22)
    .border({ width: 1, color: AppColors.border })
  }

  @Builder
  NetworkHeroCard() {
    Column({ space: 14 }) {
      Row() {
        Column({ space: 5 }) {
          Text(this.networkTitle)
            .fontSize(24)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.networkCaption)
            .fontSize(13)
            .fontColor('#D7E3FF')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Column({ space: 2 }) {
          Text(this.networkRssiLabel)
            .fontSize(28)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
          Text('dBm')
            .fontSize(12)
            .fontColor('#D7E3FF')
        }
        .alignItems(HorizontalAlign.End)
      }
      .width('100%')

      Row({ space: 8 }) {
        InfoPill({ label: this.networkBandLabel, color: AppColors.green })
        InfoPill({ label: this.getDownloadPillLabel(), color: '#F04F93' })
        InfoPill({ label: this.getUploadPillLabel(), color: '#20BFC6' })
        InfoPill({ label: this.networkSignalLabel, color: AppColors.orange })
      }

      Column({ space: 8 }) {
        Row() {
          this.NetworkPair('IP', this.getNetworkIpDisplayLabel())
          this.NetworkPair('网关', this.networkGatewayLabel)
        }
        Row() {
          this.NetworkPair('DNS', this.networkDnsLabel)
          this.NetworkPair('IPv6', this.networkIpv6Label)
        }
        Row() {
          this.NetworkPair('网卡', this.networkInterfaceLabel)
          this.NetworkPair('更新', this.networkUpdatedLabel)
        }
      }
      .width('100%')

      if (this.networkNoticeLabel.length > 0) {
        Text(this.networkNoticeLabel)
          .fontSize(11)
          .fontColor('#E7EEFF')
          .lineHeight(16)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }

      this.SignalLine()
    }
    .width('100%')
    .padding(18)
    .linearGradient({
      angle: 135,
      colors: [[0x1E63F0, 0.0], [0x4350D8, 1.0]]
    })
    .borderRadius(24)
  }

  @Builder
  SpeedTestPanel() {
    Column({ space: 14 }) {
      Row() {
        Column({ space: 4 }) {
          Text('带宽测速')
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor('#10251B')
          Text(this.getBandwidthTargetLabel())
            .fontSize(12)
            .fontColor('#6C7771')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Text(this.getSpeedPanelBadgeLabel())
          .fontSize(12)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.checkState === RUN_STATE_CHECKING ? '#0D6B3F' : (this.isSpeedTestCancelled() ? '#9A6500' : '#4A6559'))
          .padding({ left: 10, right: 10, top: 6, bottom: 6 })
          .backgroundColor(this.checkState === RUN_STATE_CHECKING ? '#E2F6EA' : (this.isSpeedTestCancelled() ? '#FFF3D6' : '#EEF4F1'))
          .borderRadius(14)
      }
      .width('100%')

      this.SpeedPhaseStrip()

      Row({ space: 10 }) {
        this.SpeedMetricCard('download')
        this.SpeedMetricCard('upload')
      }
      .width('100%')
      .height(116)

      Column({ space: 8 }) {
        Progress({ value: this.speedProgress, total: 100, type: ProgressType.Linear })
          .width('100%')
          .height(8)
          .color(this.getSpeedProgressColor())
          .backgroundColor('#E7EEE9')

        Row() {
          Text(this.getSpeedPhaseText())
            .fontSize(12)
            .fontColor('#65736C')
            .layoutWeight(1)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.getSpeedTransferLabel())
            .fontSize(12)
            .fontColor('#8A9590')
        }
        .width('100%')
      }
      .width('100%')

      Row() {
        Column({ space: 2 }) {
          Text(this.getSpeedPanelStatusLabel())
            .fontSize(13)
            .fontWeight(FontWeight.Bold)
            .fontColor('#15261D')
          Text(this.statusMessage)
            .fontSize(11)
            .fontColor('#7C8781')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Text(this.getSpeedActionLabel())
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
          .height(44)
          .padding({ left: 18, right: 18 })
          .textAlign(TextAlign.Center)
          .backgroundColor(this.checkState === RUN_STATE_CHECKING ? '#D9534F' : '#11884F')
          .borderRadius(22)
          .onClick(() => {
            this.handleSpeedAction();
          })
      }
      .width('100%')
      .padding({ top: 4 })
    }
    .width('100%')
    .padding(18)
    .backgroundColor('#FFFFFF')
    .borderRadius(22)
    .border({ width: 1, color: '#E1E8E4' })
    .shadow({ radius: 14, color: '#1010251B', offsetY: 4 })
  }

  @Builder
  SpeedPhaseStrip() {
    Row({ space: 6 }) {
      this.SpeedPhaseChip('延迟', 'latency')
      this.SpeedPhaseChip('下载', 'download')
      this.SpeedPhaseChip('上传', 'upload')
      this.SpeedPhaseChip('报告', 'done')
    }
    .width('100%')
  }

  @Builder
  SpeedPhaseChip(label: string, phase: string) {
    Row({ space: 5 }) {
      Circle()
        .width(7)
        .height(7)
        .fill(this.isSpeedPhaseReached(phase) ? this.getSpeedPhaseColor(phase) : '#C9D2CD')
      Text(label)
        .fontSize(12)
        .fontWeight(this.speedPhase === phase ? FontWeight.Bold : FontWeight.Medium)
        .fontColor(this.isSpeedPhaseReached(phase) ? '#163024' : '#87918C')
    }
    .layoutWeight(1)
    .height(34)
    .justifyContent(FlexAlign.Center)
    .backgroundColor(this.speedPhase === phase ? '#ECF8F1' : '#F6F8F7')
    .borderRadius(17)
    .border({ width: 1, color: this.speedPhase === phase ? '#BEE8CF' : '#E8EEEA' })
  }

  @Builder
  SpeedMetricCard(kind: string) {
    Column({ space: 7 }) {
      Row() {
        Text(this.getMetricIcon(kind))
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.getMetricColor(kind))
          .width(30)
          .height(30)
          .textAlign(TextAlign.Center)
          .backgroundColor(this.isMetricActive(kind) ? '#FFFFFF' : '#F2F6F4')
          .borderRadius(15)
        Text(this.getMetricLabel(kind))
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.isMetricActive(kind) ? '#FFFFFF' : '#52615A')
          .layoutWeight(1)
      }
      .width('100%')

      Row({ space: 4 }) {
        Text(this.getMetricSpeed(kind) > 0 ? this.formatSpeedNumber(this.getMetricSpeed(kind)) : '--')
          .fontSize(31)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.isMetricActive(kind) ? '#FFFFFF' : '#13251C')
          .maxLines(1)
        Text('Mbps')
          .fontSize(11)
          .fontColor(this.isMetricActive(kind) ? '#E8FFF1' : '#87918C')
          .margin({ top: 13 })
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)

      Text(this.getMetricBytes(kind) > 0 ? `已传输 ${this.formatBytes(this.getMetricBytes(kind))}` : '等待采样')
        .fontSize(11)
        .fontColor(this.isMetricActive(kind) ? '#E9FFF2' : '#8A9590')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
    }
    .layoutWeight(1)
    .height('100%')
    .padding(13)
    .backgroundColor(this.isMetricActive(kind) ? this.getMetricColor(kind) : '#F8FAF9')
    .borderRadius(18)
    .border({ width: 1, color: this.isMetricActive(kind) ? this.getMetricColor(kind) : '#E3EAE6' })
  }

  @Builder
  SpeedReportCard() {
    Column({ space: 14 }) {
      Row() {
        Column({ space: 3 }) {
          Text('测速报告')
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor('#10251B')
          Text(this.isSpeedTestCancelled() ? '本次测速已取消' : (this.hasSpeedReport() ? this.getReportTimeLabel() : '完成 10 秒测速后生成'))
            .fontSize(12)
            .fontColor('#7A8580')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Text(this.isSpeedTestCancelled() ? '已取消' : (this.hasSpeedReport() ? this.getSpeedQualityLabel() : '未生成'))
          .fontSize(12)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.isSpeedTestCancelled() ? '#B57900' : (this.hasSpeedReport() ? this.getSpeedQualityColor() : '#8A9590'))
          .padding({ left: 10, right: 10, top: 6, bottom: 6 })
          .backgroundColor(this.isSpeedTestCancelled() ? '#FFF3D6' : (this.hasSpeedReport() ? this.getSpeedQualityTint() : '#EEF3F0'))
          .borderRadius(14)
      }
      .width('100%')

      if (this.isSpeedTestCancelled()) {
        Column({ space: 8 }) {
          Text('本次测速已取消，未生成成功报告。')
            .fontSize(13)
            .fontColor('#707B75')
            .lineHeight(20)
            .width('100%')
          Text('后续下载/上传阶段结果会被忽略；重新开始后会按约 10 秒目标预算分阶段测速。')
            .fontSize(12)
            .fontColor('#B57900')
            .width('100%')
        }
        .width('100%')
        .padding(14)
        .backgroundColor('#FFF9EC')
        .borderRadius(16)
      } else if (this.hasSpeedReport()) {
        Row({ space: 10 }) {
          this.ReportPrimaryMetric('下载', this.formatMbps(this.score.downloadMbps), '#F04F93')
          this.ReportPrimaryMetric('上传', this.formatMbps(this.score.uploadMbps), '#20BFC6')
        }
        .width('100%')
        .height(78)

        Column({ space: 8 }) {
          Row({ space: 8 }) {
            this.ReportMetric('延迟', this.formatMs(this.score.latencyMs), 'Ping')
            this.ReportMetric('抖动', this.formatMs(this.score.jitterMs), 'Jitter')
          }
          .width('100%')
          .height(64)
          Row({ space: 8 }) {
            this.ReportMetric('下载数据', this.formatBytes(this.score.downloadBytes), this.getDownloadDataCaption())
            this.ReportMetric('上传数据', this.formatBytes(this.getReportUploadBytes()), this.getUploadDataCaption())
          }
          .width('100%')
          .height(64)
        }
        .width('100%')

        Text(`${this.getScoreBandwidthStageSummary(this.score)} · 实测 ${this.formatDuration(this.score.testDurationMs)}`)
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor('#4F6258')
          .width('100%')
          .padding({ left: 12, right: 12, top: 8, bottom: 8 })
          .backgroundColor('#EEF6F2')
          .borderRadius(12)

        Column({ space: 8 }) {
          Text('适用场景')
            .fontSize(14)
            .fontWeight(FontWeight.Bold)
            .fontColor('#1A2B22')
          Row({ space: 8 }) {
            this.UsagePill('网页浏览', this.score.downloadMbps >= 5)
            this.UsagePill('视频会议', this.score.downloadMbps >= 10 && this.score.uploadMbps >= 3 && this.score.latencyMs <= 100)
            this.UsagePill('4K 视频', this.score.downloadMbps >= 25)
          }
          .width('100%')
          Row({ space: 8 }) {
            this.UsagePill('手游/漫游', this.score.latencyMs > 0 && this.score.latencyMs <= 60 && this.score.jitterMs <= 25)
            this.UsagePill('大文件上传', this.score.uploadMbps >= 10)
          }
          .width('100%')
        }
        .width('100%')
        .padding(12)
        .backgroundColor('#F7FAF8')
        .borderRadius(16)

        Text(this.getSpeedReportConclusion())
          .fontSize(13)
          .fontColor('#5F6B66')
          .lineHeight(20)
          .width('100%')
      } else {
        Column({ space: 8 }) {
          Text('报告会包含下载、上传、延迟、抖动、传输数据量和使用场景判断。')
            .fontSize(13)
            .fontColor('#707B75')
            .lineHeight(20)
            .width('100%')
          Text('上传和下载会分开执行，避免两个方向互相抢占带宽。')
            .fontSize(12)
            .fontColor('#11884F')
            .width('100%')
        }
        .width('100%')
        .padding(14)
        .backgroundColor('#F7FAF8')
        .borderRadius(16)
      }
    }
    .width('100%')
    .padding(18)
    .backgroundColor('#FFFFFF')
    .borderRadius(22)
    .border({ width: 1, color: '#E1E8E4' })
  }

  @Builder
  ReportPrimaryMetric(label: string, value: string, color: string) {
    Column({ space: 4 }) {
      Text(label)
        .fontSize(12)
        .fontWeight(FontWeight.Bold)
        .fontColor('#65736C')
      Text(value)
        .fontSize(22)
        .fontWeight(FontWeight.Bold)
        .fontColor(color)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .layoutWeight(1)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .padding({ left: 12, right: 12 })
    .backgroundColor('#F8FAF9')
    .borderRadius(16)
    .border({ width: 1, color: '#E4ECE7' })
  }

  @Builder
  ReportMetric(label: string, value: string, caption: string) {
    Column({ space: 3 }) {
      Text(label)
        .fontSize(11)
        .fontColor('#8A9590')
      Text(value)
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor('#15261D')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      Text(caption)
        .fontSize(10)
        .fontColor('#A1AAA6')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .layoutWeight(1)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .padding({ left: 10, right: 10 })
    .backgroundColor('#FFFFFF')
    .borderRadius(14)
    .border({ width: 1, color: '#E8EEEA' })
  }

  @Builder
  UsagePill(label: string, ok: boolean) {
    Row({ space: 5 }) {
      Text(ok ? '✓' : '!')
        .fontSize(12)
        .fontWeight(FontWeight.Bold)
        .fontColor(ok ? '#11884F' : '#C46B00')
      Text(label)
        .fontSize(11)
        .fontWeight(FontWeight.Medium)
        .fontColor(ok ? '#224133' : '#78511E')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .layoutWeight(1)
    .height(30)
    .justifyContent(FlexAlign.Center)
    .padding({ left: 6, right: 6 })
    .backgroundColor(ok ? '#E9F7EF' : '#FFF5E5')
    .borderRadius(15)
  }

  @Builder
  CheckButton() {
    Column({ space: 10 }) {
      if (this.checkState === RUN_STATE_CHECKING) {
        Column({ space: 14 }) {
          this.LiveTestingIcon()
          Row({ space: 10 }) {
            this.LiveDownloadBadge()
            this.LiveUploadBadge()
          }
          Text(this.getSpeedPhaseText())
            .fontSize(13)
            .fontColor('#5F6B66')
          Text('取消测试')
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
            .height(42)
            .padding({ left: 18, right: 18 })
            .textAlign(TextAlign.Center)
            .backgroundColor('#D9534F')
            .borderRadius(21)
            .onClick(() => {
              this.cancelHealthCheck();
            })
        }
        .height(260)
        .justifyContent(FlexAlign.Center)
      } else {
        Stack({ alignContent: Alignment.Center }) {
          Circle()
            .width(214)
            .height(214)
            .fill(Color.Transparent)
            .stroke('#DCEBE2')
            .strokeWidth(1)
          Circle()
            .width(188)
            .height(188)
            .fill(Color.Transparent)
            .stroke('#BDE8CD')
            .strokeWidth(1)
          Circle()
            .width(162)
            .height(162)
            .fill(Color.Transparent)
            .stroke('#7AD99F')
            .strokeWidth(1)
          Column({ space: 8 }) {
            Text(this.hasSpeedReport() ? '重新体检' : '开始体检')
              .fontSize(30)
              .fontWeight(FontWeight.Bold)
              .fontColor('#FFFFFF')
            Text('轻触扫描网络健康')
              .fontSize(12)
              .fontColor('#E4FFF0')
          }
          .width(146)
          .height(146)
          .justifyContent(FlexAlign.Center)
          .backgroundColor('#18B96B')
          .borderRadius(73)
          .shadow({ radius: 18, color: '#5518B96B', offsetY: 8 })
          .onClick(() => {
            this.runHealthCheck();
          })
        }
        .height(230)
      }

      Text(this.statusMessage)
        .fontSize(13)
        .fontColor('#7B8580')
        .padding({ left: 12, right: 12, top: 7, bottom: 7 })
        .backgroundColor('#EAF2ED')
        .borderRadius(14)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  LiveTestingIcon() {
    Stack({ alignContent: Alignment.Center }) {
      Circle()
        .width(164)
        .height(164)
        .fill('#050505')
      Circle()
        .width(70)
        .height(70)
        .fill(Color.Transparent)
        .stroke('#FFFFFF')
        .strokeWidth(6)
        .strokeDashArray([3, 7])
        .rotate({ angle: this.testingTick * 18 })
        .opacity(0.95)
      Circle()
        .width(24)
        .height(24)
        .fill('#FFFFFF')

      Circle()
        .width(54)
        .height(54)
        .fill('#8B8B8B')
        .stroke('#FFFFFF')
        .strokeWidth(5)
        .position({ x: 34 + Math.round(Math.cos(this.testingTick * 0.28) * 10), y: 26 + Math.round(Math.sin(this.testingTick * 0.28) * 10) })
      Circle()
        .width(54)
        .height(54)
        .fill('#8B8B8B')
        .stroke('#FFFFFF')
        .strokeWidth(5)
        .position({ x: 82 + Math.round(Math.cos(this.testingTick * 0.28 + 3.14) * 10), y: 92 + Math.round(Math.sin(this.testingTick * 0.28 + 3.14) * 10) })
    }
    .width(164)
    .height(164)
    .borderRadius(82)
    .shadow({ radius: 16, color: '#22000000', offsetY: 6 })
  }

  @Builder
  LiveDownloadBadge() {
    Row({ space: 6 }) {
      Text('↓')
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .fontColor('#F04F93')
      Text(this.liveDownloadMbps > 0 ? this.formatMbps(this.liveDownloadMbps) : '--')
        .fontSize(17)
        .fontWeight(FontWeight.Bold)
        .fontColor('#17231D')
    }
    .width(150)
    .height(44)
    .justifyContent(FlexAlign.Center)
    .backgroundColor('#FFFFFF')
    .borderRadius(16)
    .border({ width: 1, color: '#E3EAE6' })
  }

  @Builder
  LiveUploadBadge() {
    Row({ space: 6 }) {
      Text('↑')
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .fontColor('#20BFC6')
      Text(this.liveUploadMbps > 0 ? this.formatMbps(this.liveUploadMbps) : '--')
        .fontSize(17)
        .fontWeight(FontWeight.Bold)
        .fontColor('#17231D')
    }
    .width(150)
    .height(44)
    .justifyContent(FlexAlign.Center)
    .backgroundColor('#FFFFFF')
    .borderRadius(16)
    .border({ width: 1, color: '#E3EAE6' })
  }

  @Builder
  ScoreGrid() {
    Column({ space: 10 }) {
      Row({ space: 10 }) {
        ScoreCard({ label: '网络', value: this.score.networkScore, color: AppColors.green, hint: '默认网络与连通状态' })
        ScoreCard({ label: '速度', value: this.score.speedScore, color: AppColors.blue, hint: '下载/上传带宽吞吐' })
      }
      .width('100%')
      .height(96)

      Row({ space: 10 }) {
        ScoreCard({ label: '信号', value: this.score.signalScore, color: AppColors.orange, hint: 'RSSI 与 WiFi 信号等级' })
        ScoreCard({ label: '设备', value: this.score.deviceScore, color: AppColors.purple, hint: '同网设备与风险提醒' })
      }
      .width('100%')
      .height(96)
    }
    .width('100%')
  }

  @Builder
  DiagnosisCard() {
    Column({ space: 14 }) {
      Row() {
        Text('诊断摘要')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor('#10251B')
        Blank()
        Text(this.getCheckStateLabel())
          .fontSize(12)
          .fontColor(this.getCheckStateColor())
          .padding({ left: 10, right: 10, top: 5, bottom: 5 })
          .backgroundColor(this.getCheckStateTint())
          .borderRadius(12)
      }
      Text(this.getBandwidthSummaryLabel())
        .fontSize(12)
        .fontColor('#20BFC6')
        .padding({ left: 10, right: 10, top: 5, bottom: 5 })
        .backgroundColor('#E8FBFC')
        .borderRadius(12)
      Text(this.score.summary)
        .fontSize(14)
        .fontColor('#66716C')
        .lineHeight(21)
      ForEach(this.score.suggestions, (item: string) => {
        Row({ space: 8 }) {
          Text('•')
            .fontSize(18)
            .fontColor('#18B96B')
          Text(item)
            .fontSize(13)
            .fontColor('#54615B')
            .layoutWeight(1)
        }
      }, (item: string) => item)

      Column({ space: 7 }) {
        Row() {
          Text('最近诊断日志')
            .fontSize(13)
            .fontWeight(FontWeight.Bold)
            .fontColor('#10251B')
            .layoutWeight(1)
          Text(this.diagnosticLogStatus)
            .fontSize(11)
            .fontColor(this.getDiagnosticStatusColor(this.diagnosticLogStatus))
            .padding({ left: 8, right: 8, top: 4, bottom: 4 })
            .backgroundColor(this.getDiagnosticStatusTint(this.diagnosticLogStatus))
            .borderRadius(10)
        }
        .width('100%')

        Text(this.diagnosticLogTitle)
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor('#3E4A45')

        Text(this.diagnosticLogDetail)
          .fontSize(12)
          .fontColor('#6D7772')
          .lineHeight(18)
      }
      .width('100%')
      .padding(12)
      .backgroundColor('#F7FAF8')
      .borderRadius(16)
      .border({ width: 1, color: '#E5ECE8' })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(18)
    .backgroundColor('#FFFFFF')
    .borderRadius(22)
    .border({ width: 1, color: '#E5ECE8' })
  }

  @Builder
  ToolsPage() {
    Column({ space: 10 }) {
      this.ToolsIntroCard()
      this.ToolResultCard()
      this.ToolSection('全部工具', '链路、解析、端口、局域网与本机信息', this.toolEntries)
    }
    .width('100%')
  }

  @Builder
  ToolResultCard() {
    Column({ space: 10 }) {
      Row() {
        Column({ space: 3 }) {
          Text(this.toolResultTitle)
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppColors.textPrimary)
          Text(this.toolResultStatus)
            .fontSize(12)
            .fontColor(this.toolRunning ? AppColors.orange : AppColors.primary)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Text(this.toolRunning ? '运行中' : '结果')
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.toolRunning ? AppColors.orange : AppColors.primary)
          .padding({ left: 10, right: 10, top: 5, bottom: 5 })
          .backgroundColor(this.toolRunning ? '#FFF3DA' : AppColors.primarySoft)
          .borderRadius(12)
      }
      .width('100%')

      Text(this.toolResultDetail)
        .fontSize(13)
        .fontColor(AppColors.textSecondary)
        .lineHeight(20)
        .width('100%')
    }
    .width('100%')
    .padding(16)
    .backgroundColor(AppColors.surface)
    .borderRadius(22)
    .border({ width: 1, color: AppColors.border })
  }

  @Builder
  ToolsIntroCard() {
    Row({ space: 12 }) {
      Column({ space: 4 }) {
        Text('网络工具')
          .fontSize(26)
          .fontWeight(FontWeight.Bold)
          .fontColor('#0E251B')
        Text('先测连通，再看解析，最后定位设备。')
          .fontSize(13)
          .fontColor('#6D7973')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Text(`${this.toolEntries.length}`)
        .fontSize(23)
        .fontWeight(FontWeight.Bold)
        .fontColor('#0D6B3F')
        .width(52)
        .height(52)
        .textAlign(TextAlign.Center)
        .backgroundColor('#E4F5EC')
        .borderRadius(18)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 14, bottom: 14 })
    .backgroundColor('#FFFFFF')
    .borderRadius(24)
    .border({ width: 1, color: '#E5ECE8' })
  }

  @Builder
  ToolSection(title: string, caption: string, items: Array<ToolItem>) {
    Column({ space: 7 }) {
      Row() {
        Column({ space: 1 }) {
          Text(title)
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor('#12251C')
          Text(caption)
            .fontSize(11)
            .fontColor('#7A8580')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Text(`${items.length} 项`)
          .fontSize(11)
          .fontColor('#8A9590')
          .padding({ left: 8, right: 8, top: 4, bottom: 4 })
          .backgroundColor('#EEF3F0')
          .borderRadius(10)
      }
      .width('100%')

      Grid() {
        ForEach(items, (item: ToolItem) => {
          GridItem() {
            ToolCard({ item: item })
              .height(56)
              .onClick(() => {
                this.openTool(item);
              })
          }
        }, (item: ToolItem) => item.title)
      }
      .columnsTemplate('1fr 1fr')
      .columnsGap(7)
      .rowsGap(7)
      .width('100%')
    }
    .width('100%')
  }

  async openTool(item: ToolItem): Promise<void> {
    if (!item.available || item.route.length === 0) {
      return;
    }
    try {
      await this.getUIContext().getRouter().pushUrl({ url: item.route });
    } catch (error) {
      this.toolResultTitle = '页面跳转失败';
      this.toolResultStatus = '请检查页面注册配置';
      this.toolResultDetail = item.route;
    }
  }

  @Builder
  DevicesPage() {
    Column({ space: 16 }) {
      Row() {
        SectionHeader({ title: '设备管理', caption: this.deviceRefreshMessage })
          .layoutWeight(1)
        Text(this.devicesRefreshing ? '刷新中' : '刷新')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.devicesRefreshing ? AppColors.textTertiary : AppColors.primary)
          .height(36)
          .padding({ left: 14, right: 14 })
          .backgroundColor(this.devicesRefreshing ? '#EEF3F0' : AppColors.primarySoft)
          .borderRadius(18)
          .onClick(() => {
            this.refreshDevices();
          })
      }
      .width('100%')
      Row({ space: 10 }) {
        this.DeviceMetric('在线设备', this.getOnlineDeviceCount().toString(), AppColors.green)
        this.DeviceMetric('新发现', this.getNewDeviceCount().toString(), AppColors.orange)
        this.DeviceMetric('离线', this.getOfflineDeviceCount().toString(), AppColors.textTertiary)
      }
      .width('100%')

      if (this.devices.length === 0) {
        this.EmptyDeviceState()
      } else {
        ForEach(this.devices, (item: DeviceItem) => {
          this.DeviceRow(item)
        }, (item: DeviceItem) => item.name + item.ip + item.status)
      }
    }
    .width('100%')
  }

  @Builder
  DeviceMetric(label: string, value: string, color: string) {
    Column({ space: 4 }) {
      Text(value)
        .fontSize(28)
        .fontWeight(FontWeight.Bold)
        .fontColor(color)
      Text(label)
        .fontSize(12)
        .fontColor('#6E7974')
    }
    .layoutWeight(1)
    .height(92)
    .justifyContent(FlexAlign.Center)
    .backgroundColor('#FFFFFF')
    .borderRadius(20)
    .border({ width: 1, color: '#E5ECE8' })
  }

  @Builder
  DeviceRow(item: DeviceItem) {
    Row({ space: 12 }) {
      Text(item.isTrusted ? '✓' : '!')
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor('#FFFFFF')
        .width(46)
        .height(46)
        .textAlign(TextAlign.Center)
        .backgroundColor(item.isTrusted ? '#18B96B' : '#F6A623')
        .borderRadius(16)
      Column({ space: 5 }) {
        Row() {
          Text(item.name)
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor('#17271F')
            .layoutWeight(1)
          Text(item.status)
            .fontSize(11)
            .fontColor(item.status === '新发现' ? '#F6A623' : (item.status === '离线' ? '#9AA3A0' : '#18B96B'))
        }
        Text(`${item.ip} · ${item.vendor}`)
          .fontSize(12)
          .fontColor('#67736E')
        Text(`${item.mac} · ${item.lastSeen}`)
          .fontSize(11)
          .fontColor('#9AA3A0')
        Text(item.evidenceSource.length > 0 ? `证据：${item.evidenceSource}` : '证据：未记录')
          .fontSize(11)
          .fontColor('#66736E')
          .lineHeight(17)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding(14)
    .backgroundColor('#FFFFFF')
    .borderRadius(20)
    .border({ width: 1, color: '#E5ECE8' })
  }

  @Builder
  EmptyDeviceState() {
    Column({ space: 8 }) {
      Text(this.devicesRefreshing ? '正在扫描真实设备' : '暂无真实设备记录')
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .fontColor('#17271F')
      Text(this.devicesRefreshing ? this.deviceRefreshMessage : '点击刷新后，只显示本机、默认网关和 TCP 探测到的同网在线主机。')
        .fontSize(13)
        .fontColor('#6D7772')
        .lineHeight(20)
        .textAlign(TextAlign.Center)
      Text(this.devicesRefreshing ? DEVICE_EVIDENCE_BOUNDARY : this.deviceEmptyReason)
        .fontSize(12)
        .fontColor('#8A9490')
        .lineHeight(18)
        .textAlign(TextAlign.Center)
    }
    .width('100%')
    .padding(20)
    .backgroundColor('#FFFFFF')
    .borderRadius(20)
    .border({ width: 1, color: '#E5ECE8' })
  }

  @Builder
  ProfilePage() {
    Column({ space: 16 }) {
      Row({ space: 14 }) {
        Text('☺')
          .fontSize(34)
          .fontColor('#DDE8E2')
          .width(64)
          .height(64)
          .textAlign(TextAlign.Center)
          .backgroundColor('#EEF3F0')
          .borderRadius(32)
        Column({ space: 4 }) {
          Text('我的')
            .fontSize(22)
            .fontWeight(FontWeight.Bold)
            .fontColor('#26352E')
          Text('测试记录和设备信息仅保存在本机')
            .fontSize(13)
            .fontColor('#7B8580')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        Text('›')
          .fontSize(28)
          .fontColor('#B6BEBA')
      }
      .width('100%')
      .padding(18)
      .backgroundColor('#FFFFFF')
      .borderRadius(22)

      Row() {
        this.ProfileStat(this.history.length.toString(), '本地记录')
        Divider().vertical(true).height(50).color('#EDF1EF')
        this.ProfileStat(this.devices.length.toString(), '设备档案')
      }
      .width('100%')
      .height(100)
      .backgroundColor('#FFFFFF')
      .borderRadius(22)

      this.HistoryPanel()
      this.ProfileMenu('本机设备记录', '', true)
      Row() {
        Text('设置')
          .fontSize(18)
          .fontColor('#6D7772')
          .layoutWeight(1)
        Text('›')
          .fontSize(26)
          .fontColor('#BCC4C0')
      }
      .width('100%')
      .height(58)
      .padding({ left: 18, right: 18 })
      .backgroundColor('#FFFFFF')
      .borderRadius(18)
      .onClick(() => {
        this.settingOpen = true;
      })
      this.ProfileMenu('关于网络诊断工具', '1.0.0', false)
      Blank()
      Text('京ICP备13025710号-27A')
        .fontSize(11)
        .fontColor('#B8C0BC')
        .width('100%')
        .textAlign(TextAlign.Center)
        .margin({ top: 60 })
    }
    .width('100%')
  }

  @Builder
  HistoryPanel() {
    Column({ space: 10 }) {
      Row() {
        Text('本地测试历史')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.textPrimary)
        Blank()
        Text(`${this.history.length} 条`)
          .fontSize(13)
          .fontColor(AppColors.textTertiary)
      }
      .width('100%')

      if (this.history.length === 0) {
        Text('暂无记录。完成体检或运行工具后会自动保存最近 8 条结果。')
          .fontSize(13)
          .fontColor(AppColors.textSecondary)
          .lineHeight(20)
          .width('100%')
      } else {
        ForEach(this.history.slice(0, 3), (item: DiagnosticRecord) => {
          Row() {
            Column({ space: 4 }) {
              Text(item.title)
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor(AppColors.textPrimary)
              Text(item.detail)
                .fontSize(12)
                .fontColor(AppColors.textSecondary)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)

            Text(item.time)
              .fontSize(12)
              .fontColor(AppColors.textTertiary)
          }
          .width('100%')
        }, (item: DiagnosticRecord) => item.title + item.time)
      }
    }
    .width('100%')
    .padding(18)
    .backgroundColor(AppColors.surface)
    .borderRadius(22)
  }

  @Builder
  SettingsPage() {
    Column() {
      Scroll() {
        Column({ space: 0 }) {
          this.SettingRow(new SettingItem('设置自动扫描时间', this.autoScanTime), 'autoScanTime')
          this.SettingRow(new SettingItem('诊断目标', this.getHttpTargetLabel()), 'httpTarget')
          this.SettingSwitchRow('漫游震动开关')
          Divider().height(10).color('#F2F4F3')
          this.SettingRow(new SettingItem('隐私说明', '仅本机诊断'), '')
          this.SettingRow(new SettingItem('常见问题', '权限与能力说明'), '')
          this.SettingRow(new SettingItem('关于', '网络诊断工具 1.0.0'), '')
        }
        .width('100%')
      }
      .layoutWeight(1)
    }
    .width('100%')
    .layoutWeight(1)
    .backgroundColor('#F6F8F7')
  }

  @Builder
  SettingRow(item: SettingItem, action: string) {
    Row() {
      Text(item.title)
        .fontSize(18)
        .fontColor('#4B5651')
        .layoutWeight(1)
      Text(item.value)
        .fontSize(16)
        .fontColor('#17895C')
      Text('›')
        .fontSize(24)
        .fontColor('#BCC4C0')
        .margin({ left: 10 })
    }
    .width('100%')
    .height(58)
    .padding({ left: 20, right: 20 })
    .backgroundColor('#FFFFFF')
    .onClick(() => {
      if (action === 'autoScanTime') {
        this.cycleAutoScanTime();
      } else if (action === 'httpTarget') {
        this.cycleHttpTarget();
      }
    })
  }

  @Builder
  SettingSwitchRow(title: string) {
    Row() {
      Text(title)
        .fontSize(18)
        .fontColor('#4B5651')
        .layoutWeight(1)
      Toggle({ type: ToggleType.Switch, isOn: this.roamVibrate })
        .selectedColor('#18B96B')
        .onChange((isOn: boolean) => {
          this.roamVibrate = isOn;
        })
      Text('›')
        .fontSize(24)
        .fontColor('#BCC4C0')
        .margin({ left: 10 })
    }
    .width('100%')
    .height(58)
    .padding({ left: 20, right: 20 })
    .backgroundColor('#FFFFFF')
  }

  @Builder
  DrawerOverlay() {
    Row() {
      Column() {
        Column({ space: 8 }) {
          Text('☺')
            .fontSize(42)
            .fontColor('#D6F4E4')
            .width(88)
            .height(88)
            .textAlign(TextAlign.Center)
            .backgroundColor('#0B4B2D')
            .borderRadius(44)
          Text('本地模式')
            .fontSize(24)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
          Text('数据仅保存在当前设备')
            .fontSize(15)
            .fontColor('#B8D1C4')
        }
        .width('100%')
        .padding({ top: 38, bottom: 30 })
        .linearGradient({ angle: 145, colors: [[0x073B24, 0.0], [0x0D6B3F, 1.0]] })

        Column({ space: 0 }) {
          ForEach(this.drawerItems, (item: DrawerItem) => {
            Row({ space: 16 }) {
              Text(item.icon)
                .fontSize(18)
                .fontColor('#A8B0AC')
                .width(26)
                .textAlign(TextAlign.Center)
              Text(item.title)
                .fontSize(19)
                .fontColor('#4D5752')
            }
            .width('100%')
            .height(62)
            .padding({ left: 22, right: 22 })
          }, (item: DrawerItem) => item.title)
          Blank()
          Row({ space: 16 }) {
            Text('⚙')
              .fontSize(20)
              .fontColor('#A8B0AC')
              .width(26)
              .textAlign(TextAlign.Center)
            Text('设置')
              .fontSize(19)
              .fontColor('#4D5752')
          }
          .width('100%')
          .height(62)
          .padding({ left: 22, right: 22 })
          .border({ width: { top: 1 }, color: '#EEF1EF' })
          .onClick(() => {
            this.drawerOpen = false;
            this.settingOpen = true;
          })
        }
        .layoutWeight(1)
        .width('100%')
        .backgroundColor('#FFFFFF')
      }
      .width('72%')
      .height('100%')
      .backgroundColor('#FFFFFF')

      Blank()
        .height('100%')
        .backgroundColor('#88000000')
        .onClick(() => {
          this.drawerOpen = false;
        })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  BottomTabs() {
    Column() {
      Row({ space: 4 }) {
        ForEach(this.tabs, (tab: NavTab, index: number) => {
          Column({ space: 3 }) {
            Text(tab.icon)
              .fontSize(17)
              .fontWeight(this.activeTab === index ? FontWeight.Bold : FontWeight.Regular)
              .fontColor(this.activeTab === index ? '#0D6B3F' : '#9AA3A0')
            Text(tab.title)
              .fontSize(11)
              .fontWeight(this.activeTab === index ? FontWeight.Bold : FontWeight.Regular)
              .fontColor(this.activeTab === index ? '#0D3A27' : '#8A938F')
              .maxLines(1)
          }
          .layoutWeight(1)
          .height(58)
          .justifyContent(FlexAlign.Center)
          .backgroundColor(this.activeTab === index ? '#DFF4EA' : '#00FFFFFF')
          .borderRadius(24)
          .onClick(() => {
            this.activeTab = index;
          })
        }, (tab: NavTab) => tab.title)
      }
      .width('100%')
      .height(70)
      .padding({ left: 8, right: 8, top: 6, bottom: 6 })
      .backgroundColor('#FBFDFB')
      .borderRadius(34)
      .border({ width: 1, color: '#E7EEEA' })
      .shadow({ radius: 18, color: '#1A10251B', offsetY: 6 })
    }
    .width('100%')
    .padding({ left: 18, right: 18, top: 8, bottom: 12 })
    .backgroundColor('#00FFFFFF')
  }

  @Builder
  NetworkPair(label: string, value: string) {
    Row({ space: 5 }) {
      Text(`${label}:`)
        .fontSize(13)
        .fontColor('#C8D6FF')
      Text(value)
        .fontSize(13)
        .fontColor('#FFFFFF')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .layoutWeight(1)
  }

  @Builder
  SignalLine() {
    Row({ space: 4 }) {
      ForEach([0, 1, 2, 3, 4, 5, 6, 7], (item: number) => {
        Line()
          .height(2)
          .layoutWeight(1)
          .backgroundColor(item <= this.networkSignalLevel ? '#FFFFFF' : '#7E9DFF')
      }, (item: number) => item.toString())
    }
    .width('100%')
    .padding({ top: 4 })
  }

  @Builder
  HelpStrip(title: string, detail: string) {
    Column({ space: 10 }) {
      Row() {
        Divider().layoutWeight(1).color('#DDE4E0')
        Text(title)
          .fontSize(14)
          .fontColor('#75817B')
          .margin({ left: 14, right: 14 })
        Divider().layoutWeight(1).color('#DDE4E0')
      }
      Text('咨询网络助手')
        .fontSize(17)
        .fontWeight(FontWeight.Bold)
        .fontColor('#FFFFFF')
        .textAlign(TextAlign.Center)
        .width(180)
        .height(42)
        .backgroundColor('#15975C')
        .borderRadius(21)
      Text(detail)
        .fontSize(12)
        .fontColor('#9AA3A0')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Center)
    .padding({ top: 10, bottom: 18 })
  }

  @Builder
  ProfileStat(value: string, label: string) {
    Column({ space: 6 }) {
      Text(value)
        .fontSize(24)
        .fontWeight(FontWeight.Bold)
        .fontColor('#B8C0BC')
      Text(label)
        .fontSize(15)
        .fontColor('#A3ACA8')
    }
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  ProfileMenu(title: string, value: string, showArrow: boolean) {
    Row() {
      Text(title)
        .fontSize(18)
        .fontColor('#6D7772')
        .layoutWeight(1)
      if (value.length > 0) {
        Text(value)
          .fontSize(17)
          .fontColor('#B2BAB6')
          .margin({ right: 8 })
      }
      if (showArrow) {
        Text('›')
          .fontSize(26)
          .fontColor('#BCC4C0')
      }
    }
    .width('100%')
    .height(58)
    .padding({ left: 18, right: 18 })
    .backgroundColor('#FFFFFF')
    .borderRadius(18)
  }

  getSelectedHealthTarget(): LatencyTarget {
    const target = findLatencyTargetByHost(this.httpTarget);
    return target ? target : new LatencyTarget('自定义', this.httpTarget, this.httpTarget);
  }

  getHttpTargetLabel(): string {
    return formatLatencyTargetLabel(this.getSelectedHealthTarget());
  }

  selectHttpTarget(target: LatencyTarget): void {
    if (this.httpTarget === target.host) {
      return;
    }
    this.httpTarget = target.host;
    this.statusMessage = `已选择诊断目标：${target.name}`;
    this.addHistory('诊断目标', `切换为 ${formatLatencyTargetLabel(target)}`, '已保存');
  }

  getOnlineDeviceCount(): number {
    let count = 0;
    this.devices.forEach((item: DeviceItem) => {
      if (item.status !== '离线') {
        count++;
      }
    });
    return count;
  }

  getNewDeviceCount(): number {
    let count = 0;
    this.devices.forEach((item: DeviceItem) => {
      if (item.status === '新发现') {
        count++;
      }
    });
    return count;
  }

  getOfflineDeviceCount(): number {
    let count = 0;
    this.devices.forEach((item: DeviceItem) => {
      if (item.status === '离线') {
        count++;
      }
    });
    return count;
  }

  getNowLabel(): string {
    const now = new Date();
    const hour = now.getHours().toString().padStart(2, '0');
    const minute = now.getMinutes().toString().padStart(2, '0');
    return `${hour}:${minute}`;
  }

  prepareInitialNetworkLoadingState(): void {
    this.initialSnapshotLoading = true;
    this.snapshot = new NetworkSnapshot();
    this.devices = [];
    this.statusMessage = '首页已显示，正在后台读取真实网络信息';
    this.deviceRefreshMessage = '正在后台读取网络快照；不会展示模拟设备';
    this.deviceEmptyReason = DEVICE_EMPTY_REASON;
    this.networkTitle = '当前网络';
    this.networkCaption = '首屏已就绪 · 正在读取真实网络信息';
    this.networkRssiLabel = '--';
    this.networkBandLabel = '频段读取中';
    this.networkSignalLabel = '信号读取中';
    this.networkSignalLevel = 0;
    this.networkIpLabel = '系统未返回';
    this.networkGatewayLabel = '系统未返回';
    this.networkDnsLabel = '系统未返回';
    this.networkIpv6Label = '系统未返回';
    this.networkInterfaceLabel = '系统未返回';
    this.networkUpdatedLabel = '读取中';
    this.networkNoticeLabel = '正在读取默认网络与 WiFi 信息，结果返回后自动更新';
    this.updateDiagnosticLog('启动诊断', '首页先显示默认状态，网络快照正在后台读取。', '未开始');
  }

  startNetworkChangeListener(): void {
    this.networkChangeService.start((event: NetworkChangeEvent): void => {
      this.refreshNetworkSnapshotAfterChange(event);
    }, (message: string): void => {
      this.handleNetworkChangeLimited(message);
    }, 1500);
  }

  stopNetworkChangeListener(): void {
    this.networkChangeService.stop();
  }

  handleNetworkChangeLimited(message: string): void {
    if (!this.pageActive) {
      return;
    }
    this.statusMessage = `${message}；自动刷新受限，可继续手动体检或刷新设备`;
    this.updateDiagnosticLog('网络变化监听', `${message}。系统 API 受限时不会伪造网络变化，手动刷新仍可用。`, '受限');
  }

  async refreshNetworkSnapshotAfterChange(event: NetworkChangeEvent): Promise<void> {
    if (!this.pageActive) {
      return;
    }
    const requestId = this.nextNetworkSnapshotRequestId();
    const keepRunningStatus = this.checkState === RUN_STATE_CHECKING;
    if (!keepRunningStatus) {
      this.statusMessage = `${event.reason}，正在自动刷新网络快照...`;
    }

    try {
      const latestSnapshot = await this.readNetworkSnapshot();
      if (!this.canApplyNetworkSnapshotRequest(requestId)) {
        return;
      }
      this.initialSnapshotLoading = false;
      this.setNetworkSnapshot(latestSnapshot);
      this.devices = this.buildRealDeviceList(latestSnapshot, []);
      this.deviceEmptyReason = this.getDeviceEmptyReason(latestSnapshot);
      this.deviceRefreshMessage = this.devices.length === 0 ? '网络已变化但未取得设备证据；可手动刷新尝试真实扫描' : '网络已变化，已更新本机/网关证据，可手动扫描设备';
      if (!keepRunningStatus) {
        this.statusMessage = latestSnapshot.ip === '--' ? '网络已变化，快照刷新受限，可手动体检继续验证' : `网络已变化，已刷新默认网络 ${latestSnapshot.ip}`;
        this.updateDiagnosticLog('网络变化自动刷新', `${event.reason}：${this.getSnapshotDiagnosticDetail(latestSnapshot)}`, latestSnapshot.ip === '--' ? '受限' : '完成');
      }
    } catch (error) {
      if (!this.canApplyNetworkSnapshotRequest(requestId)) {
        return;
      }
      this.initialSnapshotLoading = false;
      const limitedSnapshot = new NetworkSnapshot();
      limitedSnapshot.ssid = '--';
      limitedSnapshot.networkType = '自动刷新失败';
      limitedSnapshot.networkSource = '网络变化监听';
      limitedSnapshot.limitationMessage = '网络变化后默认网络或 WiFi 信息系统未返回/权限受限，可继续尝试体检测速';
      this.setNetworkSnapshot(limitedSnapshot);
      this.devices = [];
      this.deviceEmptyReason = this.getDeviceEmptyReason(limitedSnapshot);
      this.deviceRefreshMessage = '网络变化后快照刷新受限；不会展示无证据设备';
      if (!keepRunningStatus) {
        this.statusMessage = `${event.reason}后快照刷新受限，可继续尝试体检测速`;
        this.updateDiagnosticLog('网络变化自动刷新', `${event.reason}后默认网络或 WiFi 信息受限，未伪造网络状态；测速入口仍可尝试。`, '受限');
      }
    }
  }

  nextNetworkSnapshotRequestId(): number {
    this.networkSnapshotRequestId++;
    return this.networkSnapshotRequestId;
  }

  canApplyNetworkSnapshotRequest(requestId: number): boolean {
    return this.pageActive && requestId === this.networkSnapshotRequestId;
  }

  clearSnapshotDisplayTimer(): void {
    if (this.snapshotDisplayTimerId >= 0) {
      clearTimeout(this.snapshotDisplayTimerId);
      this.snapshotDisplayTimerId = -1;
    }
  }

  setNetworkSnapshot(snapshot: NetworkSnapshot): void {
    this.snapshot = snapshot;
    this.updateNetworkSnapshotDisplay(snapshot);
    this.clearSnapshotDisplayTimer();
    this.snapshotDisplayTimerId = setTimeout(() => {
      this.snapshotDisplayTimerId = -1;
      if (!this.pageActive) {
        return;
      }
      this.updateNetworkSnapshotDisplay(this.snapshot);
    }, 50);
  }

  updateNetworkSnapshotDisplay(snapshot: NetworkSnapshot): void {
    this.networkTitle = this.getNetworkTitle(snapshot);
    this.networkCaption = this.getNetworkStatusCaption(snapshot);
    this.networkRssiLabel = snapshot.rssi === 0 ? '--' : `${snapshot.rssi}`;
    this.networkBandLabel = snapshot.band > 5000 ? '5G' : (snapshot.band > 0 ? '2.4G' : '频段未返回');
    this.networkSignalLabel = this.getSignalLevelLabel(snapshot);
    this.networkSignalLevel = snapshot.rssi === 0 ? 0 : snapshot.signalLevel;
    this.networkIpLabel = this.formatSnapshotField(snapshot.ip);
    this.networkGatewayLabel = this.formatSnapshotField(snapshot.gateway);
    this.networkDnsLabel = this.formatDnsSnapshot(snapshot);
    this.networkIpv6Label = this.formatSnapshotField(snapshot.ipv6);
    this.networkInterfaceLabel = this.formatSnapshotField(snapshot.interfaceName);
    this.networkUpdatedLabel = this.formatSnapshotTime(snapshot.updatedAt);
    this.networkNoticeLabel = this.getSnapshotNoticeLabel(snapshot);
  }

  formatSnapshotTime(value: number): string {
    if (value <= 0) {
      return '未刷新';
    }
    const date = new Date(value);
    const hour = date.getHours().toString().padStart(2, '0');
    const minute = date.getMinutes().toString().padStart(2, '0');
    const second = date.getSeconds().toString().padStart(2, '0');
    return `${hour}:${minute}:${second}`;
  }

  formatSnapshotField(value: string): string {
    if (value.length === 0 || value === '--') {
      return '系统未返回';
    }
    return value;
  }

  hasReadableWifiIdentity(snapshot: NetworkSnapshot): boolean {
    return snapshot.ssid.length > 0 &&
      snapshot.ssid !== '--' &&
      snapshot.ssid !== 'WiFi 信息受限' &&
      snapshot.ssid !== '网络信息受限' &&
      snapshot.ssid !== '未连接 WiFi';
  }

  getNetworkTitle(snapshot: NetworkSnapshot): string {
    if (this.hasReadableWifiIdentity(snapshot)) {
      return snapshot.ssid;
    }
    if (snapshot.hasDefaultNet) {
      return '默认网络';
    }
    return '当前网络';
  }

  extractFirstIPv4(value: string): string {
    const parts = value.split(' ');
    for (let index = 0; index < parts.length; index++) {
      const candidate = parts[index].replace('，', '').replace('。', '');
      if (parseIPv4(candidate).length === 4) {
        return candidate;
      }
    }
    return '';
  }

  getNetworkIpDisplayLabel(): string {
    if (this.networkIpLabel !== '系统未返回') {
      return this.networkIpLabel;
    }
    const statusIp = this.extractFirstIPv4(this.statusMessage);
    return statusIp.length > 0 ? statusIp : this.networkIpLabel;
  }

  formatDnsSnapshot(snapshot: NetworkSnapshot): string {
    if (snapshot.dnsList.length > 0) {
      const visible: Array<string> = snapshot.dnsList.slice(0, 2);
      const suffix = snapshot.dnsList.length > 2 ? ` 等 ${snapshot.dnsList.length} 个` : '';
      return `${visible.join(' / ')}${suffix}`;
    }
    return snapshot.dns === '--' || snapshot.dns.length === 0 ? '系统未返回/受限' : snapshot.dns;
  }

  getSystemDnsProbeTarget(snapshot: NetworkSnapshot): string {
    if (snapshot.dnsList.length > 0) {
      return snapshot.dnsList[0];
    }
    return snapshot.dns === '--' || snapshot.dns.length === 0 ? '' : snapshot.dns;
  }

  getSignalLevelLabel(snapshot: NetworkSnapshot): string {
    if (!snapshot.isWifiActive || snapshot.rssi === 0 || snapshot.signalLevel <= 0) {
      return '信号未返回';
    }
    if (snapshot.signalLevel >= 4) {
      return '信号优秀';
    }
    if (snapshot.signalLevel >= 3) {
      return '信号良好';
    }
    if (snapshot.signalLevel >= 2) {
      return '信号一般';
    }
    return '信号较弱';
  }

  getNetworkStatusCaption(snapshot: NetworkSnapshot): string {
    if (this.initialSnapshotLoading) {
      return '首屏已就绪 · 正在读取真实网络信息';
    }
    if (snapshot.networkType === '读取失败' && !snapshot.hasDefaultNet) {
      return '网络详情读取受限 · 可继续尝试测速';
    }
    const source = snapshot.networkSource.length > 0 ? snapshot.networkSource : '系统网络';
    if (snapshot.isEmulatorNetwork) {
      return `${source} · 默认网络出口测速`;
    }
    const hasWifiIdentity = this.hasReadableWifiIdentity(snapshot);
    if (snapshot.hasDefaultNet) {
      if (snapshot.isWifiActive && hasWifiIdentity) {
        return `WiFi 已连接 · ${snapshot.networkType}`;
      }
      if (snapshot.isWifiActive) {
        return `${source} · WiFi 详情未返回，测速可用`;
      }
      return `${source} · 默认网络出口测速`;
    }
    if (snapshot.isWifiActive) {
      return hasWifiIdentity ? `WiFi 已连接 · ${snapshot.networkType}` : 'WiFi 状态可用 · 默认网络未确认';
    }
    if (snapshot.limitationMessage.length > 0) {
      return '网络信息受限 · 未取得默认网络详情';
    }
    return '未检测到可用默认网络';
  }

  getSnapshotNoticeLabel(snapshot: NetworkSnapshot): string {
    const notices: Array<string> = [];
    if (snapshot.isEmulatorNetwork) {
      notices.push('当前为模拟器 NAT，不能代表真机 WiFi 扫描能力');
    }
    if (snapshot.limitationMessage.length > 0) {
      notices.push(snapshot.limitationMessage);
    }
    return notices.join('；');
  }

  getCheckStateLabel(): string {
    if (this.checkState === RUN_STATE_CHECKING) {
      return '检测中';
    }
    if (this.checkState === RUN_STATE_SUCCESS) {
      return '正常';
    }
    if (this.checkState === RUN_STATE_ERROR) {
      return '失败';
    }
    if (this.checkState === RUN_STATE_LIMITED) {
      return '受限';
    }
    if (this.checkState === RUN_STATE_PARTIAL) {
      return '部分完成';
    }
    if (this.checkState === RUN_STATE_CANCELLED) {
      return '已取消';
    }
    if (this.checkState === RUN_STATE_NO_WIFI) {
      return '默认网络';
    }
    return '未开始';
  }

  getCheckStateColor(): string {
    if (this.checkState === RUN_STATE_ERROR) {
      return '#E84D4F';
    }
    if (this.checkState === RUN_STATE_LIMITED || this.checkState === RUN_STATE_NO_WIFI || this.checkState === RUN_STATE_PARTIAL || this.checkState === RUN_STATE_CANCELLED) {
      return '#B57900';
    }
    if (this.checkState === RUN_STATE_CHECKING) {
      return '#0D6B3F';
    }
    return '#18B96B';
  }

  getCheckStateTint(): string {
    if (this.checkState === RUN_STATE_ERROR) {
      return '#FDECEC';
    }
    if (this.checkState === RUN_STATE_LIMITED || this.checkState === RUN_STATE_NO_WIFI || this.checkState === RUN_STATE_PARTIAL || this.checkState === RUN_STATE_CANCELLED) {
      return '#FFF3D6';
    }
    return '#E8F6EE';
  }

  getDiagnosticStatusColor(status: string): string {
    if (status.indexOf('失败') >= 0) {
      return '#E84D4F';
    }
    if (status.indexOf('受限') >= 0 || status.indexOf('部分') >= 0 || status.indexOf('取消') >= 0 || status.indexOf('未开始') >= 0) {
      return '#B57900';
    }
    return '#11884F';
  }

  getDiagnosticStatusTint(status: string): string {
    if (status.indexOf('失败') >= 0) {
      return '#FDECEC';
    }
    if (status.indexOf('受限') >= 0 || status.indexOf('取消') >= 0 || status.indexOf('未开始') >= 0) {
      return '#FFF3D6';
    }
    return '#E5F6ED';
  }

  updateDiagnosticLog(title: string, detail: string, status: string): void {
    this.diagnosticLogTitle = title;
    this.diagnosticLogDetail = detail;
    this.diagnosticLogStatus = status;
  }

  getSnapshotDiagnosticDetail(snapshot: NetworkSnapshot): string {
    const defaultNet = snapshot.hasDefaultNet ? '默认网络可用' : '默认网络未确认';
    const source = snapshot.networkSource.length > 0 ? snapshot.networkSource : '系统未返回来源';
    const parts: Array<string> = [
      defaultNet,
      `来源 ${source}`,
      `IP ${this.formatSnapshotField(snapshot.ip)}`,
      `网关 ${this.formatSnapshotField(snapshot.gateway)}`,
      `DNS ${this.formatDnsSnapshot(snapshot)}`,
      `网卡 ${this.formatSnapshotField(snapshot.interfaceName)}`
    ];
    if (snapshot.ipv6 !== '--') {
      parts.push(`IPv6 ${snapshot.ipv6}`);
    }
    if (snapshot.limitationMessage.length > 0) {
      parts.push(snapshot.limitationMessage);
    }
    if (snapshot.isEmulatorNetwork) {
      parts.push('模拟器 NAT 已标记，设备发现结果不能等同真机局域网');
    }
    return parts.join('；');
  }

  getHealthDiagnosticDetail(score: HealthScore): string {
    const uploadBytesText = score.uploadSuccess ? this.formatBytes(score.uploadBytes) :
      (score.uploadConfirmedBytes > 0 ? `${this.formatBytes(score.uploadConfirmedBytes)} 已发送未确认` : this.formatBytes(score.uploadBytes));
    const parts: Array<string> = [
      `节点 ${score.speedNodeName.length > 0 ? score.speedNodeName : SPEED_TEST_NODE_NAME}`,
      `下载 ${this.formatMbps(score.downloadMbps)} / ${this.formatBytes(score.downloadBytes)}`,
      `上传 ${this.formatMbps(score.uploadMbps)} / ${uploadBytesText}`,
      this.getScoreBandwidthStageSummary(score),
      `延迟 ${this.formatMs(score.latencyMs)}`,
      `抖动 ${this.formatMs(score.jitterMs)}`,
      `耗时 ${this.formatDuration(score.testDurationMs)}`
    ];
    if (score.speedErrorMessage.length > 0) {
      parts.push(score.speedErrorMessage);
    }
    return parts.join('；');
  }

  addHistory(title: string, detail: string, status: string): void {
    const nextRecord = new DiagnosticRecord(title, detail, this.getNowLabel(), status);
    const nextHistory = [nextRecord, ...this.history];
    this.history = nextHistory.length > 8 ? nextHistory.slice(0, 8) : nextHistory;
  }

  cycleAutoScanTime(): void {
    const options: Array<string> = ['5秒', '15秒', '30秒', '手动'];
    const currentIndex = options.indexOf(this.autoScanTime);
    this.autoScanTime = options[(currentIndex + 1) % options.length];
    this.addHistory('设置更新', `自动扫描时间调整为 ${this.autoScanTime}`, '已保存');
  }

  cycleHttpTarget(): void {
    let currentIndex = -1;
    for (let index = 0; index < this.healthTargets.length; index++) {
      if (this.healthTargets[index].host === this.httpTarget) {
        currentIndex = index;
      }
    }
    const nextTarget = this.healthTargets[(currentIndex + 1) % this.healthTargets.length];
    this.httpTarget = nextTarget.host;
    this.addHistory('设置更新', `诊断目标切换为 ${formatLatencyTargetLabel(nextTarget)}`, '已保存');
  }

  async refreshDevices(): Promise<void> {
    if (this.devicesRefreshing) {
      return;
    }

    this.devicesRefreshing = true;
    this.deviceRefreshMessage = '正在读取当前网络信息...';
    try {
      const latestSnapshot = await this.readNetworkSnapshot();
      this.setNetworkSnapshot(latestSnapshot);
      this.devices = this.buildRealDeviceList(latestSnapshot, []);
      this.deviceEmptyReason = this.getDeviceEmptyReason(latestSnapshot);

      const candidateResult = LanScanService.buildLanCandidateResult(
        latestSnapshot.ip,
        latestSnapshot.gateway,
        false,
        latestSnapshot.isEmulatorNetwork
      );
      const hosts = candidateResult.candidates;

      if (hosts.length === 0) {
        const reason = candidateResult.reason.length > 0 ? candidateResult.reason : '系统未返回/受限：未生成局域网候选地址。';
        this.deviceRefreshMessage = '未获取到可扫描候选；不会生成设备记录';
        this.addHistory('设备刷新', `${reason} ${DEVICE_EMPTY_REASON} ${latestSnapshot.limitationMessage}`, '受限');
        return;
      }

      const ports: Array<number> = [22, 80, 139, 443, 445, 554, 8080];
      this.deviceRefreshMessage = candidateResult.notice.length > 0 ?
        `正在扫描 ${hosts.length} 个候选地址；${candidateResult.notice}` :
        `正在扫描 ${hosts.length} 个候选地址...`;
      const scannedDevices = await LanScanService.scanHosts(hosts, ports, 420, undefined, (progress: ScanProgress) => {
        this.deviceRefreshMessage = `扫描中 ${progress.scanned}/${progress.total}：${progress.currentHost}`;
      });
      this.devices = this.buildRealDeviceList(latestSnapshot, scannedDevices);
      this.deviceRefreshMessage = this.devices.length === 0 ? '未发现真实设备证据；请检查防火墙、AP 隔离、权限或模拟器 NAT' : `刷新完成：展示 ${this.devices.length} 条真实证据，TCP 扫描发现 ${scannedDevices.length} 个开放端口主机`;
      this.addHistory('设备刷新', this.devices.length === 0 ? DEVICE_EMPTY_REASON : `展示 ${this.devices.length} 条真实证据，TCP 扫描发现 ${scannedDevices.length} 个开放端口主机。`, this.devices.length === 0 ? '受限' : '完成');
    } catch (error) {
      this.deviceRefreshMessage = '刷新失败；仅保留已有真实证据，请检查网络权限、默认网络、防火墙或模拟器 NAT';
      if (this.devices.length === 0) {
        this.deviceEmptyReason = DEVICE_EMPTY_REASON;
      }
      this.addHistory('设备刷新', '读取或扫描真实设备失败，未生成模拟设备。', '失败');
    } finally {
      this.devicesRefreshing = false;
    }
  }

  buildRealDeviceList(snapshot: NetworkSnapshot, scannedDevices: Array<LanDeviceResult>): Array<DeviceItem> {
    const result: Array<DeviceItem> = [];
    const seenIps: Array<string> = [];

    if (snapshot.ip !== '--') {
      result.push(new DeviceItem(
        '本机设备',
        snapshot.ip,
        snapshot.bssid === '--' ? 'BSSID 系统未返回' : `Wi-Fi BSSID ${snapshot.bssid}`,
        snapshot.networkType,
        '本机',
        '刚刚',
        true,
        this.buildLocalDeviceEvidence(snapshot)
      ));
      seenIps.push(snapshot.ip);
    }

    if (snapshot.gateway !== '--' && seenIps.indexOf(snapshot.gateway) < 0) {
      result.push(new DeviceItem(
        '默认网关',
        snapshot.gateway,
        'MAC 未读取',
        '默认路由',
        '网关',
        '刚刚',
        true,
        this.buildGatewayEvidence(snapshot)
      ));
      seenIps.push(snapshot.gateway);
    }

    scannedDevices.forEach((device: LanDeviceResult) => {
      if (device.ip.length === 0 || seenIps.indexOf(device.ip) >= 0 || !device.online || device.openPorts.length === 0) {
        return;
      }
      result.push(new DeviceItem(
        this.getScannedDeviceName(device),
        device.ip,
        'MAC 未读取',
        this.formatOpenPortLabel(device.openPorts),
        '新发现',
        device.latencyMs > 0 ? `${device.latencyMs}ms` : 'TCP 可达',
        false,
        this.buildScannedDeviceEvidence(device)
      ));
      seenIps.push(device.ip);
    });

    return result;
  }

  getDeviceEmptyReason(snapshot: NetworkSnapshot): string {
    const parts: Array<string> = [DEVICE_EMPTY_REASON];
    if (snapshot.limitationMessage.length > 0) {
      parts.push(snapshot.limitationMessage);
    }
    if (snapshot.isEmulatorNetwork) {
      parts.push('当前疑似模拟器 NAT，仅代表模拟器/宿主机网络，不能按真机局域网在线设备解读。');
    }
    parts.push(DEVICE_EVIDENCE_BOUNDARY);
    return parts.join(' ');
  }

  buildLocalDeviceEvidence(snapshot: NetworkSnapshot): string {
    const parts: Array<string> = [`当前设备本机信息 IP ${snapshot.ip}`];
    if (snapshot.interfaceName !== '--') {
      parts.push(`网卡 ${snapshot.interfaceName}`);
    }
    if (snapshot.networkSource.length > 0) {
      parts.push(`来源 ${snapshot.networkSource}`);
    }
    if (snapshot.isEmulatorNetwork) {
      parts.push('疑似模拟器 NAT，仅代表当前运行环境');
    }
    return parts.join('；');
  }

  buildGatewayEvidence(snapshot: NetworkSnapshot): string {
    const parts: Array<string> = [`默认网关 ${snapshot.gateway}`];
    if (snapshot.networkSource.length > 0) {
      parts.push(`网关来源 ${snapshot.networkSource}`);
    }
    if (snapshot.limitationMessage.length > 0) {
      parts.push(snapshot.limitationMessage);
    }
    if (snapshot.isEmulatorNetwork) {
      parts.push('疑似模拟器 NAT 虚拟网关，需真机同 Wi-Fi 复测');
    }
    return parts.join('；');
  }

  buildScannedDeviceEvidence(device: LanDeviceResult): string {
    const parts: Array<string> = [`TCP 开放端口 ${this.formatOpenPortEvidence(device.openPorts)}`];
    parts.push(`扫描来源 ${device.source.length > 0 ? device.source : 'TCP'}`);
    if (device.latencyMs > 0) {
      parts.push(`连接耗时 ${device.latencyMs}ms`);
    }
    return parts.join('；');
  }

  getScannedDeviceName(device: LanDeviceResult): string {
    if (this.hasOpenPort(device, 554)) {
      return '疑似视频设备';
    }
    if (this.hasOpenPort(device, 80) || this.hasOpenPort(device, 443) || this.hasOpenPort(device, 8080)) {
      return '疑似 Web 设备';
    }
    if (this.hasOpenPort(device, 139) || this.hasOpenPort(device, 445)) {
      return '疑似文件共享设备';
    }
    if (this.hasOpenPort(device, 22)) {
      return 'SSH 主机';
    }
    return '在线主机';
  }

  hasOpenPort(device: LanDeviceResult, port: number): boolean {
    for (let index = 0; index < device.openPorts.length; index++) {
      if (device.openPorts[index].port === port) {
        return true;
      }
    }
    return false;
  }

  formatOpenPortLabel(ports: Array<PortDefinition>): string {
    if (ports.length === 0) {
      return 'TCP 可达';
    }
    const labels: Array<string> = [];
    ports.forEach((port: PortDefinition) => {
      labels.push(`${port.name}/${port.port}`);
    });
    return labels.join('、');
  }

  formatOpenPortEvidence(ports: Array<PortDefinition>): string {
    if (ports.length === 0) {
      return '未记录';
    }
    const labels: Array<string> = [];
    ports.forEach((port: PortDefinition) => {
      labels.push(`${port.protocol}/${port.port} ${port.name}`);
    });
    return labels.join('、');
  }

  async runTool(item: ToolItem): Promise<void> {
    if (this.toolRunning) {
      return;
    }

    this.toolRunning = true;
    this.toolResultTitle = item.title;
    this.toolResultStatus = '检测中';
    this.toolResultDetail = '正在执行检测，请稍候。';

    try {
      if (item.title === '本机信息') {
        this.toolResultDetail = await this.runLocalInfoTool();
      } else if (item.title === 'DNS') {
        this.toolResultDetail = await this.runDnsTool();
      } else if (item.title === 'TCP') {
        this.toolResultDetail = await this.runTcpTool();
      } else if (item.title === 'UDP') {
        this.toolResultDetail = await this.runUdpTool();
      } else if (item.title === 'Ping') {
        this.toolResultDetail = await this.runPingTool();
      } else if (item.title === 'Traceroute') {
        this.toolResultDetail = await this.runTracerouteTool();
      } else if (item.title === '局域网扫描') {
        this.toolResultDetail = await this.runLanScanTool();
      } else if (item.title === '摄像头检测') {
        this.toolResultDetail = await this.runCameraScanTool();
      } else if (item.title === 'NetBIOS 扫描') {
        this.toolResultDetail = await this.runNetBiosScanTool();
      } else if (item.title === '连接测试') {
        this.toolResultDetail = await this.runConnectionTool();
      } else if (item.title === '延迟测试') {
        this.toolResultDetail = await this.runLatencyTool();
      } else {
        this.toolResultDetail = await this.runHttpTool();
      }
      this.toolResultStatus = this.toolResultDetail.indexOf('失败') >= 0 || this.toolResultDetail.indexOf('不可达') >= 0 ? '需排查' : '完成';
    } catch (error) {
      this.toolResultStatus = '失败';
      this.toolResultDetail = `${item.title} 执行失败。请检查网络权限、目标地址和真机网络能力。`;
    }

    this.toolRunning = false;
    this.addHistory(item.title, this.toolResultDetail, this.toolResultStatus);
  }

  async runLocalInfoTool(): Promise<string> {
    const latestSnapshot = await this.readNetworkSnapshot();
    this.setNetworkSnapshot(latestSnapshot);
    return `本机 IP ${latestSnapshot.ip}，网关 ${latestSnapshot.gateway}，DNS ${this.formatDnsSnapshot(latestSnapshot)}，SSID ${latestSnapshot.ssid}，信号 ${latestSnapshot.rssi || '--'} dBm，网络状态：${latestSnapshot.networkType}。`;
  }

  async runDnsTool(): Promise<string> {
    const startedAt = Date.now();
    const addresses = await this.resolveHost(this.httpTarget);
    const duration = Date.now() - startedAt;
    if (addresses.length === 0) {
      return `${this.httpTarget} 解析失败。优先检查 DNS 配置、网络出口和域名拼写。`;
    }
    return `${this.httpTarget} 解析成功，耗时 ${duration}ms，返回 ${addresses.join(', ')}。若 HTTP 仍失败，问题更可能在 TCP/应用层。`;
  }

  async runTcpTool(): Promise<string> {
    const latency = await this.probeTcp(this.httpTarget, this.tcpPort, 3000);
    if (latency <= 0) {
      return `${this.httpTarget}:${this.tcpPort} TCP 不可达。请检查服务监听、防火墙、代理或运营商出口策略。`;
    }
    return `${this.httpTarget}:${this.tcpPort} TCP 可达，握手耗时约 ${latency}ms。服务端口和基础链路正常，可继续检查 HTTP 状态码和业务接口。`;
  }

  async runUdpTool(): Promise<string> {
    const latestSnapshot = await this.readNetworkSnapshot();
    const dnsServer = this.getSystemDnsProbeTarget(latestSnapshot);
    if (dnsServer.length === 0) {
      return '系统未返回 DNS 服务器列表/权限受限，未发送 UDP DNS 探测；请先在本机信息确认系统 DNS，或在 UDP 工具中手动输入目标。';
    }
    const sent = await this.sendUdpDnsProbe(dnsServer);
    if (!sent) {
      return `UDP 探测发送失败，目标 ${dnsServer}:53。请检查系统网络权限、DNS 地址和 UDP 出口策略。`;
    }
    return `UDP DNS 探测报文已发送到 ${dnsServer}:53（系统 DNS：${this.formatDnsSnapshot(latestSnapshot)}）。移动系统不保证应用层收到响应；若 DNS 解析工具同时失败，重点排查 UDP/53 或 DNS 服务。`;
  }

  async runPingTool(): Promise<string> {
    const samples = await this.measureHttpSamples(3);
    if (samples.length === 0) {
      return `${this.httpTarget} 连续 3 次应用层探测均失败。目标不可达、DNS 异常或 HTTPS 出口可能受阻。`;
    }
    return `应用层 Ping：3 次成功 ${samples.length} 次，${this.formatLatencyStats(samples)}。该结果用于替代 ICMP 判断可达性和抖动。`;
  }

  async runTracerouteTool(): Promise<string> {
    const latestSnapshot = await this.readNetworkSnapshot();
    this.setNetworkSnapshot(latestSnapshot);
    const dnsAddresses = await this.resolveHost(this.httpTarget);
    const tcpLatency = await this.probeTcp(this.httpTarget, 443, 3000);
    const httpLatency = await this.measureHttpLatency();
    const steps: Array<string> = [];
    steps.push(latestSnapshot.ip === '--' ? '本机地址：未获取' : `本机地址：${latestSnapshot.ip}`);
    steps.push(latestSnapshot.gateway === '--' ? '默认网关：未获取' : `默认网关：${latestSnapshot.gateway}`);
    steps.push(dnsAddresses.length === 0 ? 'DNS：解析失败' : `DNS：${dnsAddresses[0]}`);
    steps.push(tcpLatency > 0 ? `TCP 443：${tcpLatency}ms` : 'TCP 443：不可达');
    steps.push(httpLatency > 0 ? `HTTP：${httpLatency}ms` : 'HTTP：失败');
    return `路径分段诊断：${steps.join(' -> ')}。这不是内核 TTL Traceroute，但能定位故障在本机/网关/DNS/TCP/HTTP 哪一层。`;
  }

  async runLanScanTool(): Promise<string> {
    const hosts = await this.getLanCandidates();
    const ports: Array<number> = [22, 80, 443, 445];
    const findings = await this.scanHosts(hosts, ports, 450);
    if (findings.length === 0) {
      return `已探测 ${hosts.length} 个候选地址的 22/80/443/445 端口，未发现开放端口。若要完整资产发现，需要更长扫描时间或系统级 ARP 能力。`;
    }
    return `发现 ${findings.length} 个候选资产：${findings.join('；')}。可优先核对网关、NAS、Web 管理页和文件共享。`;
  }

  async runCameraScanTool(): Promise<string> {
    const hosts = await this.getLanCandidates();
    const ports: Array<number> = [80, 443, 554, 8000, 8080, 8899];
    const findings = await this.scanHosts(hosts, ports, 450);
    if (findings.length === 0) {
      return `未在候选地址中发现摄像头/NVR 常见端口。若现场有摄像头，请扩大网段扫描并检查隔离 VLAN。`;
    }
    return `疑似摄像头或视频服务：${findings.join('；')}。重点核查 RTSP 554、Web 管理端口和弱口令风险。`;
  }

  async runNetBiosScanTool(): Promise<string> {
    const hosts = await this.getLanCandidates();
    const findings = await this.scanHosts(hosts, [139, 445], 450);
    if (findings.length === 0) {
      return `未发现 139/445 开放主机。当前候选范围内 SMB/NetBIOS 暴露风险较低。`;
    }
    return `发现 SMB/NetBIOS 暴露：${findings.join('；')}。建议确认是否为办公终端/NAS，并检查共享权限。`;
  }

  async runConnectionTool(): Promise<string> {
    let hasNet = false;
    try {
      hasNet = await connection.hasDefaultNet();
    } catch (error) {
      hasNet = false;
    }
    const dnsAddresses = await this.resolveHost(this.httpTarget);
    const tcpLatency = await this.probeTcp(this.httpTarget, 443, 3000);
    const httpLatency = await this.measureHttpLatency();
    return `连接链路：默认网络 ${hasNet ? '可用' : '不可用'}，DNS ${dnsAddresses.length > 0 ? '正常' : '失败'}，TCP 443 ${tcpLatency > 0 ? tcpLatency + 'ms' : '不可达'}，HTTP ${httpLatency > 0 ? httpLatency + 'ms' : '失败'}。`;
  }

  async runLatencyTool(): Promise<string> {
    const samples = await this.measureHttpSamples(5);
    if (samples.length === 0) {
      return `${this.httpTarget} 5 次延迟采样全部失败。请先运行 DNS 和 TCP 工具定位失败层级。`;
    }
    return `延迟采样：5 次成功 ${samples.length} 次，${this.formatLatencyStats(samples)}。最大值与最小值差距过大时，说明链路存在抖动。`;
  }

  async runHttpTool(): Promise<string> {
    const latency = await this.measureHttpLatency();
    if (latency <= 0) {
      return `HTTP HEAD 请求失败。请先检查 DNS 解析和 TCP 443 连通性。`;
    }
    return `HTTP HEAD 请求成功，${this.httpTarget} 响应约 ${latency}ms。应用层服务可用，可继续关注业务状态码和接口耗时。`;
  }



  async resolveHost(host: string): Promise<Array<string>> {
    try {
      const addresses = await connection.getAddressesByName(host);
      const result: Array<string> = [];
      addresses.forEach((item: connection.NetAddress) => {
        if (item.address && result.indexOf(item.address) < 0) {
          result.push(item.address);
        }
      });
      return result;
    } catch (error) {
      return [];
    }
  }

  async probeTcp(host: string, port: number, timeout: number): Promise<number> {
    const startedAt = Date.now();
    const tcp = socket.constructTCPSocketInstance();
    try {
      const resolved = parseIPv4(host).length === 4 ? [host] : await this.resolveHost(host);
      const target = resolved.length > 0 ? resolved[0] : host;
      await tcp.connect({ address: { address: target, port: port }, timeout: timeout });
      try {
        await tcp.close();
      } catch (closeError) {
      }
      return Date.now() - startedAt;
    } catch (error) {
      try {
        await tcp.close();
      } catch (closeError) {
      }
      return 0;
    }
  }

  async sendUdpDnsProbe(dnsServer: string): Promise<boolean> {
    const udp = socket.constructUDPSocketInstance();
    try {
      await udp.bind({ address: '0.0.0.0', port: 0 });
      await udp.send({ data: makeDnsQuery(this.httpTarget), address: { address: dnsServer, port: 53 } });
      try {
        await udp.close();
      } catch (closeError) {
      }
      return true;
    } catch (error) {
      try {
        await udp.close();
      } catch (closeError) {
      }
      return false;
    }
  }

  async measureHttpSamples(count: number): Promise<Array<number>> {
    const samples: Array<number> = [];
    for (let index = 0; index < count; index++) {
      const latency = await this.measureHttpLatency();
      if (latency > 0) {
        samples.push(latency);
      }
    }
    return samples;
  }

  formatLatencyStats(samples: Array<number>): string {
    if (samples.length === 0) {
      return '无有效样本';
    }
    let min = samples[0];
    let max = samples[0];
    let total = 0;
    samples.forEach((value: number) => {
      min = value < min ? value : min;
      max = value > max ? value : max;
      total += value;
    });
    return `最小 ${min}ms，平均 ${Math.round(total / samples.length)}ms，最大 ${max}ms`;
  }

  async getLanCandidates(): Promise<Array<string>> {
    const latestSnapshot = await this.readNetworkSnapshot();
    this.setNetworkSnapshot(latestSnapshot);
    return LanScanService.buildLanCandidateResult(
      latestSnapshot.ip,
      latestSnapshot.gateway,
      false,
      latestSnapshot.isEmulatorNetwork
    ).candidates;
  }

  async scanHosts(hosts: Array<string>, ports: Array<number>, timeout: number): Promise<Array<string>> {
    const findings: Array<string> = [];
    for (let hostIndex = 0; hostIndex < hosts.length; hostIndex++) {
      const openPorts: Array<number> = [];
      for (let portIndex = 0; portIndex < ports.length; portIndex++) {
        const port = ports[portIndex];
        const latency = await this.probeTcp(hosts[hostIndex], port, timeout);
        if (latency > 0) {
          openPorts.push(port);
        }
      }
      if (openPorts.length > 0) {
        findings.push(`${hosts[hostIndex]} 开放 ${openPorts.join('/')}`);
      }
    }
    return findings;
  }


  getCurrentSectionCaption(): string {
    if (this.activeTab === 1) {
      return '网络层、应用层和系统工具';
    }
    if (this.activeTab === 2) {
      return '识别同网设备与在线状态';
    }
    if (this.activeTab === 3) {
      return '我的历史、设备与设置';
    }
    return '一键体检当前网络健康';
  }

  formatBytes(bytes: number): string {
    if (bytes >= 1024 * 1024) {
      const mb = bytes / 1024 / 1024;
      return `${mb % 1 === 0 ? mb.toFixed(0) : mb.toFixed(1)} MB`;
    }
    if (bytes >= 1024) {
      const kb = bytes / 1024;
      return `${kb % 1 === 0 ? kb.toFixed(0) : kb.toFixed(1)} KB`;
    }
    return `${bytes} B`;
  }

  formatMbps(value: number): string {
    if (value <= 0) {
      return '--';
    }
    if (value >= 100) {
      return `${Math.round(value)} Mbps`;
    }
    if (value >= 10) {
      return `${value.toFixed(1)} Mbps`;
    }
    return `${value.toFixed(2)} Mbps`;
  }

  getBandwidthTargetLabel(): string {
    return `${SPEED_TEST_NODE_NAME} · 下载与上传分阶段真实测速`;
  }

  isSpeedTestCancelled(): boolean {
    return this.checkState === RUN_STATE_CANCELLED;
  }

  getSpeedPanelBadgeLabel(): string {
    if (this.checkState === RUN_STATE_CHECKING) {
      return this.getSpeedProgressLabel();
    }
    if (this.isSpeedTestCancelled()) {
      return '已取消';
    }
    return '10 秒';
  }

  getSpeedPanelStatusLabel(): string {
    if (this.checkState === RUN_STATE_CHECKING) {
      return '测速中';
    }
    if (this.isSpeedTestCancelled()) {
      return '已取消';
    }
    return this.hasSpeedReport() ? '最近报告可用' : '等待开始';
  }

  getSpeedActionLabel(): string {
    if (this.checkState === RUN_STATE_CHECKING) {
      return '取消测试';
    }
    return this.hasSpeedReport() || this.isSpeedTestCancelled() ? '重新测速' : '开始测速';
  }

  handleSpeedAction(): void {
    if (this.checkState === RUN_STATE_CHECKING) {
      this.cancelHealthCheck();
      return;
    }
    this.runHealthCheck();
  }

  getBandwidthSummaryLabel(): string {
    if (this.isSpeedTestCancelled()) {
      return '测速已取消 / 未生成报告';
    }
    if (this.score.downloadMbps <= 0 && this.score.uploadMbps <= 0) {
      return '下载 -- / 上传 --';
    }
    return `下载 ${this.formatMbps(this.score.downloadMbps)} / 上传 ${this.formatMbps(this.score.uploadMbps)}`;
  }

  getBandwidthStageLabel(stageName: string, success: boolean, partial: boolean): string {
    if (success) {
      return `${stageName}阶段成功`;
    }
    return `${stageName}阶段${partial ? '部分完成' : '失败'}`;
  }

  getBandwidthStageSummary(downloadSuccess: boolean, uploadSuccess: boolean, downloadPartial: boolean = false, uploadPartial: boolean = false): string {
    const downloadStatus = this.getBandwidthStageLabel('下载', downloadSuccess, downloadPartial);
    const uploadStatus = this.getBandwidthStageLabel('上传', uploadSuccess, uploadPartial);
    return `${downloadStatus}，${uploadStatus}`;
  }

  getScoreBandwidthStageSummary(score: HealthScore): string {
    return this.getBandwidthStageSummary(score.downloadSuccess, score.uploadSuccess, score.downloadPartial, score.uploadPartial);
  }

  getProgressBandwidthSummary(progress: BandwidthProbeProgress): string {
    const downloadMbps = this.calculateLiveProgressMbps(progress.downloadBytes, progress.downloadDurationMs);
    const uploadMbps = this.calculateLiveProgressMbps(progress.uploadBytes, progress.uploadDurationMs);
    return `下载 ${this.formatMbps(downloadMbps)} / 上传 ${this.formatMbps(uploadMbps)}`;
  }

  getCurrentDownloadMbps(): number {
    return this.checkState === RUN_STATE_CHECKING ? this.liveDownloadMbps : this.score.downloadMbps;
  }

  getCurrentUploadMbps(): number {
    return this.checkState === RUN_STATE_CHECKING ? this.liveUploadMbps : this.score.uploadMbps;
  }

  getCurrentDownloadBytes(): number {
    return this.checkState === RUN_STATE_CHECKING ? this.liveDownloadBytes : this.score.downloadBytes;
  }

  getCurrentUploadBytes(): number {
    return this.checkState === RUN_STATE_CHECKING ? this.liveUploadBytes : this.score.uploadBytes;
  }

  getMetricLabel(kind: string): string {
    return kind === 'download' ? '下载' : '上传';
  }

  getMetricIcon(kind: string): string {
    return kind === 'download' ? '↓' : '↑';
  }

  getMetricColor(kind: string): string {
    return kind === 'download' ? '#F04F93' : '#20BFC6';
  }

  getMetricSpeed(kind: string): number {
    return kind === 'download' ? this.getCurrentDownloadMbps() : this.getCurrentUploadMbps();
  }

  getMetricBytes(kind: string): number {
    return kind === 'download' ? this.getCurrentDownloadBytes() : this.getCurrentUploadBytes();
  }

  isMetricActive(kind: string): boolean {
    return this.speedPhase === kind;
  }

  getDownloadPillLabel(): string {
    const value = this.getCurrentDownloadMbps();
    return value > 0 ? `↓ ${this.formatMbps(value)}` : '下载 --';
  }

  getUploadPillLabel(): string {
    const value = this.getCurrentUploadMbps();
    return value > 0 ? `↑ ${this.formatMbps(value)}` : '上传 --';
  }

  formatSpeedNumber(value: number): string {
    if (value <= 0) {
      return '--';
    }
    if (value >= 100) {
      return Math.round(value).toString();
    }
    if (value >= 10) {
      return value.toFixed(1);
    }
    return value.toFixed(2);
  }

  formatMs(value: number): string {
    return value > 0 ? `${value}ms` : '--';
  }

  formatDuration(value: number): string {
    if (value <= 0) {
      return '--';
    }
    const seconds = value / 1000;
    return `${seconds.toFixed(1)}秒`;
  }

  hasSpeedReport(): boolean {
    if (this.isSpeedTestCancelled()) {
      return false;
    }
    return this.score.testedAt > 0 || this.score.downloadMbps > 0 || this.score.uploadMbps > 0 || this.score.speedErrorMessage.length > 0;
  }

  getReportTimeLabel(): string {
    if (!this.hasSpeedReport()) {
      return '完成 10 秒测速后生成';
    }
    const date = new Date(this.score.testedAt > 0 ? this.score.testedAt : Date.now());
    const hour = date.getHours().toString().padStart(2, '0');
    const minute = date.getMinutes().toString().padStart(2, '0');
    return `${hour}:${minute} · 实测 ${this.formatDuration(this.score.testDurationMs)}`;
  }

  getSpeedQualityLabel(): string {
    const download = this.score.downloadMbps;
    const upload = this.score.uploadMbps;
    const latency = this.score.latencyMs;
    const jitter = this.score.jitterMs;
    if (this.score.speedErrorMessage.length > 0 && (this.score.downloadPartial || this.score.uploadPartial || this.score.latencyPartial || !this.score.latencySuccess)) {
      return download > 0 || upload > 0 ? '部分完成' : '失败';
    }
    if (download >= 100 && upload >= 30 && (latency === 0 || latency <= 40) && jitter <= 20) {
      return '优秀';
    }
    if (download >= 50 && upload >= 10 && (latency === 0 || latency <= 80) && jitter <= 40) {
      return '良好';
    }
    if (download >= 10 && upload >= 3) {
      return '一般';
    }
    if (download > 0 || upload > 0) {
      return '偏弱';
    }
    return '失败';
  }

  getSpeedQualityColor(): string {
    const label = this.getSpeedQualityLabel();
    if (label === '优秀' || label === '良好') {
      return '#11884F';
    }
    if (label === '一般' || label === '部分完成') {
      return '#B57900';
    }
    return '#D94B4B';
  }

  getSpeedQualityTint(): string {
    const label = this.getSpeedQualityLabel();
    if (label === '优秀' || label === '良好') {
      return '#E5F6ED';
    }
    if (label === '一般' || label === '部分完成') {
      return '#FFF3D6';
    }
    return '#FDECEC';
  }

  getSpeedReportConclusion(): string {
    if (this.score.downloadMbps <= 0 && this.score.uploadMbps <= 0) {
      return this.score.speedErrorMessage.length > 0 ? this.score.speedErrorMessage : '本次未获得有效上传/下载结果，请检查网络出口、代理或测速节点可达性。';
    }
    if (this.score.speedErrorMessage.length > 0) {
      return `${this.score.speedErrorMessage} 本次实测：下载 ${this.formatMbps(this.score.downloadMbps)} / ${this.formatBytes(this.score.downloadBytes)}，上传 ${this.formatMbps(this.score.uploadMbps)} / ${this.formatBytes(this.getReportUploadBytes())}。`;
    }
    const quality = this.getSpeedQualityLabel();
    const latencyText = this.score.latencyMs > 0 ? `延迟 ${this.score.latencyMs}ms` : '延迟未采样';
    const jitterText = this.score.jitterMs > 0 ? `抖动 ${this.score.jitterMs}ms` : '抖动较低或样本不足';
    if (quality === '优秀' || quality === '良好') {
      return `本次下载 ${this.formatMbps(this.score.downloadMbps)}、上传 ${this.formatMbps(this.score.uploadMbps)}，${latencyText}，${jitterText}。日常浏览、会议和高清视频场景表现稳定。`;
    }
    if (quality === '一般') {
      return `本次下载 ${this.formatMbps(this.score.downloadMbps)}、上传 ${this.formatMbps(this.score.uploadMbps)}，${latencyText}，${jitterText}。可满足基础使用，高峰期建议复测。`;
    }
    return `本次带宽偏弱：下载 ${this.formatMbps(this.score.downloadMbps)}、上传 ${this.formatMbps(this.score.uploadMbps)}。建议切换网络、靠近路由器，或关闭代理后再次测速。`;
  }

  getDownloadDataCaption(): string {
    if (this.score.downloadSuccess) {
      return this.formatDuration(this.score.downloadDurationMs);
    }
    if (this.score.downloadPartial) {
      return `部分接收 · ${this.formatDuration(this.score.downloadDurationMs)}`;
    }
    return this.score.downloadErrorMessage.length > 0 ? '失败' : this.formatDuration(this.score.downloadDurationMs);
  }

  getReportUploadBytes(): number {
    if (this.score.uploadSuccess) {
      return this.score.uploadBytes;
    }
    return this.score.uploadConfirmedBytes > 0 ? this.score.uploadConfirmedBytes : this.score.uploadBytes;
  }

  getUploadDataCaption(): string {
    if (this.score.uploadSuccess) {
      return this.formatDuration(this.score.uploadDurationMs);
    }
    if (this.score.uploadPartial) {
      return `已发送未确认 · ${this.formatDuration(this.score.uploadDurationMs)}`;
    }
    if (this.score.uploadRequestBodyBytes > 0) {
      return '未确认';
    }
    return this.score.uploadErrorMessage.length > 0 ? '失败' : this.formatDuration(this.score.uploadDurationMs);
  }

  getSpeedProgressLabel(): string {
    return `${Math.round(this.speedProgress)}% · ${this.formatDuration(this.liveElapsedMs)}`;
  }

  getSpeedTransferLabel(): string {
    if (this.isSpeedTestCancelled()) {
      return '已取消';
    }
    if (this.speedPhase === 'download') {
      return `下行 ${this.formatBytes(this.liveDownloadBytes)}`;
    }
    if (this.speedPhase === 'upload') {
      return `上行 ${this.formatBytes(this.liveUploadBytes)}`;
    }
    if (this.speedPhase === 'done') {
      return '报告已生成';
    }
    return '连接节点';
  }

  getSpeedProgressColor(): string {
    if (this.isSpeedTestCancelled()) {
      return '#B57900';
    }
    if (this.speedPhase === 'upload') {
      return '#20BFC6';
    }
    if (this.speedPhase === 'download') {
      return '#F04F93';
    }
    return '#11884F';
  }

  getSpeedPhaseColor(phase: string): string {
    if (phase === 'download') {
      return '#F04F93';
    }
    if (phase === 'upload') {
      return '#20BFC6';
    }
    if (phase === 'done') {
      return '#11884F';
    }
    return '#4F7DF0';
  }

  getSpeedPhaseOrder(phase: string): number {
    if (phase === 'latency') {
      return 1;
    }
    if (phase === 'download') {
      return 2;
    }
    if (phase === 'upload') {
      return 3;
    }
    if (phase === 'done') {
      return 4;
    }
    return 0;
  }

  isSpeedPhaseReached(phase: string): boolean {
    if (this.isSpeedTestCancelled()) {
      return false;
    }
    if (this.hasSpeedReport() && this.checkState !== RUN_STATE_CHECKING) {
      return true;
    }
    return this.getSpeedPhaseOrder(this.speedPhase) >= this.getSpeedPhaseOrder(phase);
  }

  getSpeedPhaseText(): string {
    if (this.isSpeedTestCancelled()) {
      return '测速已取消，未生成成功报告';
    }
    if (this.speedPhase === 'latency') {
      return '正在连接测速节点并采样延迟';
    }
    if (this.speedPhase === 'download') {
      return '下载阶段：正在测下行吞吐';
    }
    if (this.speedPhase === 'upload') {
      return '上传阶段：下行已锁定，正在测上行吞吐';
    }
    if (this.speedPhase === 'done') {
      return '测速完成，报告已生成';
    }
    return '点击开始后按约 10 秒目标预算分阶段测速';
  }

  resetLiveSpeed(): void {
    this.clearLiveSpeedSamples();
    this.liveDownloadMbps = 0;
    this.liveUploadMbps = 0;
    this.liveDownloadBytes = 0;
    this.liveUploadBytes = 0;
    this.speedProgress = 0;
    this.liveElapsedMs = 0;
    this.speedPhase = 'latency';
  }

  startTestingTicker(): void {
    this.stopTestingTicker();
    this.testingTick = 0;
    this.testingTimerId = setInterval(() => {
      this.testingTick = (this.testingTick + 1) % 360;
    }, 120);
  }

  stopTestingTicker(): void {
    if (this.testingTimerId >= 0) {
      clearInterval(this.testingTimerId);
      this.testingTimerId = -1;
    }
  }

  clearLiveSpeedSamples(): void {
    this.liveDownloadSpeedSamples = [];
    this.liveUploadSpeedSamples = [];
  }

  calculateLiveProgressMbps(bytes: number, durationMs: number): number {
    if (bytes <= 0 || durationMs <= 0) {
      return 0;
    }
    const mbps = bytes * 8 * 1000 / durationMs / 1000 / 1000;
    return Math.round(mbps * 100) / 100;
  }

  averageLiveSpeedSamples(samples: Array<number>): number {
    if (samples.length === 0) {
      return 0;
    }
    let weightedTotal = 0;
    let totalWeight = 0;
    for (let index = 0; index < samples.length; index++) {
      const weight = index + 1;
      weightedTotal += samples[index] * weight;
      totalWeight += weight;
    }
    if (totalWeight <= 0) {
      return 0;
    }
    return Math.round(weightedTotal / totalWeight * 100) / 100;
  }

  getSmoothedLiveProgressMbps(kind: string, bytes: number, durationMs: number): number {
    const sampleMbps = this.calculateLiveProgressMbps(bytes, durationMs);
    if (sampleMbps <= 0) {
      return kind === 'download' ? this.liveDownloadMbps : this.liveUploadMbps;
    }

    const samples = kind === 'download' ? this.liveDownloadSpeedSamples : this.liveUploadSpeedSamples;
    samples.push(sampleMbps);
    while (samples.length > LIVE_SPEED_SAMPLE_WINDOW) {
      samples.shift();
    }
    return this.averageLiveSpeedSamples(samples);
  }

  applyBandwidthProgress(progress: BandwidthProbeProgress): void {
    if (this.checkState !== RUN_STATE_CHECKING || this.speedTestCancelRequested || this.speedPhase === RUN_STATE_CANCELLED) {
      return;
    }
    const incomingOrder = this.getSpeedPhaseOrder(progress.phase);
    const currentOrder = this.getSpeedPhaseOrder(this.speedPhase);
    if (incomingOrder <= 0 || (currentOrder > 0 && incomingOrder < currentOrder)) {
      return;
    }
    this.speedPhase = progress.phase;
    this.speedProgress = progress.progress;
    this.liveElapsedMs = progress.elapsedMs;

    if (progress.phase === 'latency') {
      this.clearLiveSpeedSamples();
      this.liveDownloadBytes = 0;
      this.liveUploadBytes = 0;
      this.liveDownloadMbps = 0;
      this.liveUploadMbps = 0;
      this.statusMessage = `正在连接 ${SPEED_TEST_NODE_NAME}...`;
      return;
    }

    if (progress.phase === 'download') {
      this.liveDownloadBytes = progress.downloadBytes;
      this.liveUploadBytes = 0;
      this.liveUploadMbps = 0;
      const smoothedDownloadMbps = this.getSmoothedLiveProgressMbps('download', progress.downloadBytes, progress.downloadDurationMs);
      if (smoothedDownloadMbps > 0) {
        this.liveDownloadMbps = smoothedDownloadMbps;
        this.statusMessage = `下载测速中：${this.formatMbps(smoothedDownloadMbps)}`;
      } else {
        this.statusMessage = '下载测速中：正在接收数据';
      }
      return;
    }

    if (progress.phase === 'upload') {
      this.liveDownloadBytes = progress.downloadBytes;
      const lockedDownloadMbps = this.calculateLiveProgressMbps(progress.downloadBytes, progress.downloadDurationMs);
      if (lockedDownloadMbps > 0) {
        this.liveDownloadMbps = lockedDownloadMbps;
      } else {
        this.liveDownloadMbps = 0;
      }
      this.liveUploadBytes = progress.uploadBytes;
      const smoothedUploadMbps = this.getSmoothedLiveProgressMbps('upload', progress.uploadBytes, progress.uploadDurationMs);
      if (smoothedUploadMbps > 0) {
        this.liveUploadMbps = smoothedUploadMbps;
        this.statusMessage = `上传测速中：${this.formatMbps(smoothedUploadMbps)}`;
      } else {
        this.liveUploadMbps = 0;
        this.statusMessage = '上传测速中：正在发送数据';
      }
      return;
    }

    if (progress.phase === 'done') {
      this.liveDownloadBytes = progress.downloadBytes;
      this.liveUploadBytes = progress.uploadBytes;
      this.liveDownloadMbps = this.calculateLiveProgressMbps(progress.downloadBytes, progress.downloadDurationMs);
      this.liveUploadMbps = this.calculateLiveProgressMbps(progress.uploadBytes, progress.uploadDurationMs);
      this.statusMessage = `测速完成：${this.getProgressBandwidthSummary(progress)}`;
    }
  }

  calculateBandwidthScore(downloadMbps: number, uploadMbps: number): number {
    if (downloadMbps <= 0 && uploadMbps <= 0) {
      return -1;
    }

    const downloadScore = downloadMbps >= 100 ? 96 : (downloadMbps >= 50 ? 88 : (downloadMbps >= 20 ? 76 : (downloadMbps >= 5 ? 62 : 45)));
    const uploadScore = uploadMbps >= 30 ? 96 : (uploadMbps >= 10 ? 84 : (uploadMbps >= 3 ? 68 : (uploadMbps > 0 ? 52 : 0)));

    if (downloadMbps > 0 && uploadMbps > 0) {
      return Math.round(downloadScore * 0.7 + uploadScore * 0.3);
    }
    if (downloadMbps > 0) {
      return Math.min(downloadScore, 65);
    }
    return Math.min(uploadScore, 60);
  }

  beginHealthCheckRun(): number {
    this.speedTestRunId++;
    this.speedTestCancelRequested = false;
    return this.speedTestRunId;
  }

  canContinueHealthCheckRun(runId: number): boolean {
    return this.pageActive &&
      this.checkState === RUN_STATE_CHECKING &&
      !this.speedTestCancelRequested &&
      runId === this.speedTestRunId;
  }

  cancelHealthCheck(showResult: boolean = true): void {
    if (this.checkState !== RUN_STATE_CHECKING) {
      return;
    }
    this.speedTestCancelRequested = true;
    this.speedTestRunId++;
    this.stopTestingTicker();
    this.checkState = RUN_STATE_CANCELLED;
    this.speedPhase = 'cancelled';
    this.clearLiveSpeedSamples();
    this.liveDownloadMbps = 0;
    this.liveUploadMbps = 0;
    if (!showResult) {
      return;
    }
    this.score = new HealthScore();
    this.score.summary = '本次测速已取消，未生成带宽报告。';
    this.score.suggestions = ['可重新开始约 10 秒目标预算的分阶段测速。'];
    this.statusMessage = '测速已取消，未生成成功报告';
    this.addHistory('网络体检', '用户取消了本次真实上传/下载测速，未生成成功报告。', '已取消');
    this.updateDiagnosticLog('网络体检', '用户已取消测速；后续上传/下载阶段结果会被忽略，未生成成功报告。', '已取消');
  }

  async runHealthCheck(): Promise<void> {
    if (this.checkState === RUN_STATE_CHECKING) {
      this.cancelHealthCheck();
      return;
    }
    const runId = this.beginHealthCheckRun();
    this.checkState = RUN_STATE_CHECKING;
    this.statusMessage = '正在读取网络信息...';
    this.score = new HealthScore();
    this.resetLiveSpeed();
    this.startTestingTicker();

    let nextSnapshot: NetworkSnapshot = new NetworkSnapshot();
    let snapshotLimited: boolean = false;
    try {
      nextSnapshot = await this.readNetworkSnapshot();
      if (!this.canContinueHealthCheckRun(runId)) {
        return;
      }
    } catch (error) {
      if (!this.canContinueHealthCheckRun(runId)) {
        return;
      }
      snapshotLimited = true;
      nextSnapshot.ssid = '--';
      nextSnapshot.networkType = '默认网络状态未返回';
      nextSnapshot.networkSource = '默认网络';
      nextSnapshot.limitationMessage = '网络快照系统未返回/权限受限，仍将尝试默认网络测速';
      nextSnapshot.isWifiActive = false;
    }

    this.setNetworkSnapshot(nextSnapshot);
    if (!this.canContinueHealthCheckRun(runId)) {
      return;
    }
    this.statusMessage = `正在进行 ${SPEED_TEST_NODE_NAME} 10 秒目标测速...`;
    try {
      const nextScore: HealthScore = await this.calculateHealthScore(nextSnapshot, runId);
      if (!this.canContinueHealthCheckRun(runId)) {
        return;
      }
      this.score = nextScore;
      this.liveDownloadMbps = nextScore.downloadMbps;
      this.liveUploadMbps = nextScore.uploadMbps;
      this.liveDownloadBytes = nextScore.downloadBytes;
      this.liveUploadBytes = nextScore.uploadBytes;
      this.liveElapsedMs = nextScore.testDurationMs;
      this.speedProgress = 100;
      this.speedPhase = 'done';

      if (nextScore.downloadSuccess || nextScore.uploadSuccess) {
        if (nextScore.speedErrorMessage.length > 0) {
          this.checkState = RUN_STATE_PARTIAL;
          this.statusMessage = snapshotLimited ? `网络信息受限，测速部分完成：${this.getScoreBandwidthStageSummary(nextScore)}` : `测速部分完成：${this.getScoreBandwidthStageSummary(nextScore)}`;
          this.addHistory('网络体检', nextScore.summary, '部分完成');
          this.updateDiagnosticLog('网络体检', this.getHealthDiagnosticDetail(nextScore), '部分完成');
        } else {
          this.checkState = this.hasReadableWifiIdentity(nextSnapshot) ? RUN_STATE_SUCCESS : (nextSnapshot.hasDefaultNet ? RUN_STATE_NO_WIFI : RUN_STATE_LIMITED);
          this.statusMessage = snapshotLimited ? `网络信息受限，测速完成：${this.getBandwidthSummaryLabel()}` : `测速完成：${this.getBandwidthSummaryLabel()}`;
          this.addHistory('网络体检', nextScore.summary, this.checkState === RUN_STATE_SUCCESS ? '完成' : '受限');
          this.updateDiagnosticLog('网络体检', this.getHealthDiagnosticDetail(nextScore), this.checkState === RUN_STATE_SUCCESS ? '完成' : '受限');
        }
      } else {
        this.checkState = snapshotLimited ? RUN_STATE_LIMITED : RUN_STATE_ERROR;
        this.statusMessage = snapshotLimited ? `网络信息受限，${SPEED_TEST_NODE_NAME} 测速失败` : `${SPEED_TEST_NODE_NAME} 上传/下载测速失败，请检查网络或代理`;
        this.addHistory('网络体检', nextScore.summary, '测速失败');
        this.updateDiagnosticLog('网络体检', this.getHealthDiagnosticDetail(nextScore), '测速失败');
      }
    } catch (error) {
      if (!this.canContinueHealthCheckRun(runId)) {
        return;
      }
      this.checkState = RUN_STATE_ERROR;
      this.statusMessage = `${SPEED_TEST_NODE_NAME} 测速异常，请检查网络或代理`;
      this.addHistory('网络体检', '上传/下载测速异常，未能完成真实传输。', '测速失败');
      this.updateDiagnosticLog('网络体检', '真实上传/下载请求异常，未能生成有效测速报告。请检查默认网络、代理、证书或节点可达性。', '测速失败');
    } finally {
      if (this.speedTestRunId === runId) {
        this.speedTestCancelRequested = false;
        this.stopTestingTicker();
      }
    }
  }

  async readNetworkSnapshot(): Promise<NetworkSnapshot> {
    return NetworkInfoService.readNetworkSnapshot();
  }

  async calculateHealthScore(snapshot: NetworkSnapshot, runId: number): Promise<HealthScore> {
    const result: HealthScore = new HealthScore();
    const target = this.getSelectedHealthTarget();
    const bandwidth: BandwidthProbeResult = await this.measureBandwidth(runId);
    result.latencyMs = bandwidth.latencyMs;
    result.jitterMs = bandwidth.jitterMs;
    result.latencySuccess = bandwidth.latencySuccess;
    result.latencyPartial = bandwidth.latencyPartial;
    result.latencyErrorMessage = bandwidth.latencyErrorMessage;
    result.downloadMbps = bandwidth.downloadMbps;
    result.uploadMbps = bandwidth.uploadMbps;
    result.downloadBytes = bandwidth.downloadBytes;
    result.uploadBytes = bandwidth.uploadBytes;
    result.uploadRequestBodyBytes = bandwidth.uploadRequestBodyBytes;
    result.uploadConfirmedBytes = bandwidth.uploadConfirmedBytes;
    result.downloadDurationMs = bandwidth.downloadDurationMs;
    result.uploadDurationMs = bandwidth.uploadDurationMs;
    result.testDurationMs = bandwidth.testDurationMs;
    result.downloadSuccess = bandwidth.downloadSuccess;
    result.downloadPartial = bandwidth.downloadPartial;
    result.downloadErrorMessage = bandwidth.downloadErrorMessage;
    result.uploadSuccess = bandwidth.uploadSuccess;
    result.uploadPartial = bandwidth.uploadPartial;
    result.uploadErrorMessage = bandwidth.uploadErrorMessage;
    result.testedAt = bandwidth.testedAt;
    result.speedNodeName = bandwidth.nodeName;
    result.speedErrorMessage = bandwidth.errorMessage;
    const speedScore: number = this.calculateBandwidthScore(bandwidth.downloadMbps, bandwidth.uploadMbps);
    const hasSpeed: boolean = bandwidth.downloadSuccess || bandwidth.uploadSuccess;
    const hasWifiIdentity: boolean = this.hasReadableWifiIdentity(snapshot);
    const bandwidthStageSummary: string = this.getBandwidthStageSummary(
      bandwidth.downloadSuccess,
      bandwidth.uploadSuccess,
      bandwidth.downloadPartial,
      bandwidth.uploadPartial
    );

    if (!hasWifiIdentity) {
      result.networkScore = hasSpeed ? 58 : 40;
      result.speedScore = speedScore;
      result.signalScore = -1;
      result.deviceScore = 70;
      result.summary = hasSpeed ? `WiFi 详情系统未返回/权限受限，已通过 ${bandwidth.nodeName} 使用默认网络出口得到分阶段测速结果：${bandwidthStageSummary}，下载 ${this.formatMbps(bandwidth.downloadMbps)}，上传 ${this.formatMbps(bandwidth.uploadMbps)}，延迟 ${this.formatMs(bandwidth.latencyMs)}。` : `WiFi 详情系统未返回/权限受限，${bandwidth.nodeName} 上传/下载测速未成功。${bandwidthStageSummary}。`;
      result.suggestions = hasSpeed ? [
        'SSID、BSSID、RSSI 仅在系统返回时展示；带宽结果来自默认网络出口。',
        bandwidth.errorMessage.length > 0 ? bandwidth.errorMessage : '上传和下载已分阶段完成真实 HTTP 传输，可在真机网络下再次对比。'
      ] : ['请确认默认网络可访问当前测速节点。', '如果模拟器使用代理网络，建议真机复测上传/下载带宽。'];
      return result;
    }

    const wifiName = this.getNetworkTitle(snapshot);
    const hasSignalDetail = snapshot.rssi !== 0 && snapshot.signalLevel > 0;
    const signalScore: number = hasSignalDetail ? (snapshot.rssi >= -50 ? 95 : (snapshot.rssi >= -60 ? 86 : (snapshot.rssi >= -70 ? 72 : 55))) : -1;
    result.signalScore = signalScore;
    result.speedScore = speedScore;
    result.networkScore = Math.round(((signalScore > 0 ? signalScore : 55) + (speedScore > 0 ? speedScore : 55)) / 2);
    result.deviceScore = 82;
    result.summary = `已连接 ${wifiName}，测速节点 ${bandwidth.nodeName}，${bandwidthStageSummary}，下载 ${this.formatMbps(bandwidth.downloadMbps)}，上传 ${this.formatMbps(bandwidth.uploadMbps)}，延迟 ${this.formatMs(bandwidth.latencyMs)}，抖动 ${this.formatMs(bandwidth.jitterMs)}。`;
    result.suggestions = [
      hasSignalDetail ? (signalScore < 70 ? '信号偏弱，建议靠近路由器或检查 AP 覆盖。' : '信号质量良好，可继续观察漫游稳定性。') : 'RSSI 与信号等级系统未返回，报告不推断 WiFi 信号质量。',
      speedScore < 70 ? '上传/下载带宽偏低，可切换网络或在真机上对比测速。' : '上传/下载吞吐表现稳定，可继续观察高峰期波动。',
      bandwidth.errorMessage.length > 0 ? bandwidth.errorMessage : `连通性诊断目标仍为 ${target.name}，可在设置里切换 DNS/TCP/HTTP 工具目标。`,
      '若需要周边 WiFi 信道分析，请授予相关权限并在真机上测试。'
    ];
    return result;
  }

  async measureHttpLatency(): Promise<number> {
    return HttpProbeService.measureLatency(this.httpTarget, 3000);
  }

  async measureBandwidth(runId: number): Promise<BandwidthProbeResult> {
    return HttpProbeService.measureBandwidth(
      SPEED_TEST_NODE_NAME,
      SPEED_TEST_DOWNLOAD_URL,
      SPEED_TEST_UPLOAD_URL,
      SPEED_TEST_DOWNLOAD_BYTES,
      SPEED_TEST_UPLOAD_BYTES,
      20000,
      (progress: BandwidthProbeProgress) => {
        if (this.canContinueHealthCheckRun(runId)) {
          this.applyBandwidthProgress(progress);
        }
      },
      SPEED_TEST_DURATION_MS,
      '',
      (): boolean => {
        return !this.canContinueHealthCheckRun(runId);
      }
    );
  }
}
