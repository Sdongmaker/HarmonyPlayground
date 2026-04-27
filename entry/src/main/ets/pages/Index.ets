import connection from '@ohos.net.connection';
import socket from '@ohos.net.socket';
import { DiagnosticRecord, DrawerItem, DeviceItem, HealthScore, NavTab, NetworkSnapshot, SettingItem, ToolItem } from '../models/AppModels';
import { BandwidthProbeProgress, BandwidthProbeResult, LatencyTarget } from '../models/NetworkToolModels';
import { AppColors } from '../theme/AppTheme';
import { InfoPill } from '../components/InfoPill';
import { ScoreCard } from '../components/ScoreCard';
import { SectionHeader } from '../components/SectionHeader';
import { ToolCard } from '../components/ToolCard';
import { HttpProbeService } from '../services/HttpProbeService';
import { findLatencyTargetByHost, formatLatencyTargetLabel, getDefaultHealthTarget, getHealthTargets } from '../services/LatencyTargetCatalog';
import { NetworkInfoService } from '../services/NetworkInfoService';

const SPEED_TEST_NODE_NAME = 'Cloudflare Speed';
const SPEED_TEST_DOWNLOAD_BYTES = 4 * 1024 * 1024;
const SPEED_TEST_UPLOAD_BYTES = 1024 * 1024;
const SPEED_TEST_DURATION_MS = 10000;
const SPEED_TEST_DOWNLOAD_URL = `https://speed.cloudflare.com/__down?bytes=${SPEED_TEST_DOWNLOAD_BYTES}`;
const SPEED_TEST_UPLOAD_URL = 'https://speed.cloudflare.com/__up';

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
  @State checkState: string = 'idle';
  @State httpTarget: string = getDefaultHealthTarget().host;
  @State tcpPort: number = 443;
  @State autoScanTime: string = '5秒';
  @State roamVibrate: boolean = false;
  @State statusMessage: string = '准备读取当前网络状态';
  @State toolRunning: boolean = false;
  @State toolResultTitle: string = '等待选择工具';
  @State toolResultDetail: string = '点击任意可用工具后，会在这里显示检测结果。';
  @State toolResultStatus: string = '未开始';
  @State snapshot: NetworkSnapshot = new NetworkSnapshot();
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
  private testingTimerId: number = -1;

  private tabs: Array<NavTab> = [
    new NavTab('健康', '⌁'),
    new NavTab('网络工具', '▦'),
    new NavTab('设备', '◎'),
    new NavTab('我的', '◌')
  ];

  private healthTargets: Array<LatencyTarget> = getHealthTargets();

  private networkLayerTools: Array<ToolItem> = [
    new ToolItem('Ping', '连通性延迟', '◎', '#1E88E5', true, 'pages/tools/PingToolPage'),
    new ToolItem('Traceroute', '路由追踪', '⌁', '#9C27B0', true, 'pages/tools/TracerouteToolPage'),
    new ToolItem('DNS', '解析测试', '▤', '#2E8CA0', true, 'pages/tools/DnsToolPage'),
    new ToolItem('TCP', '端口连通', '⇄', '#F28C2B', true, 'pages/tools/TcpToolPage'),
    new ToolItem('UDP', '报文探测', '✈', '#30C75A', true, 'pages/tools/UdpToolPage'),
    new ToolItem('局域网扫描', '发现同网设备', '▭', '#5C6BE8', true, 'pages/tools/LanScanToolPage'),
    new ToolItem('摄像头检测', '识别摄像设备', '■', '#D93CEC', true, 'pages/tools/CameraDetectToolPage'),
    new ToolItem('NetBIOS 扫描', '主机名发现', '⌁', '#6370EA', true, 'pages/tools/NetBiosToolPage')
  ];

  private appLayerTools: Array<ToolItem> = [
    new ToolItem('HTTP', '请求耗时测试', '◎', '#20BFC6', true, 'pages/tools/HttpGetToolPage'),
    new ToolItem('连接测试', '网络可达性', '⌁', '#20D6C5', true, 'pages/tools/ConnectionTestToolPage'),
    new ToolItem('延迟测试', '多目标响应', '▥', '#35B957', true, 'pages/tools/LatencyTestToolPage')
  ];

  private systemTools: Array<ToolItem> = [
    new ToolItem('本机信息', 'IP 与系统网络', '▯', '#6670D8', true, 'pages/tools/LocalInfoToolPage')
  ];

  private devices: Array<DeviceItem> = [
    new DeviceItem('本机设备', '192.168.31.155', '随机化 MAC', 'HarmonyOS', '我的设备', '刚刚', true),
    new DeviceItem('客厅路由器', '192.168.31.1', '02:06:20:00:00:00', 'Xiaomi', '在线', '1 分钟前', true),
    new DeviceItem('未知手机', '192.168.31.42', '已隐藏', '未知厂商', '新发现', '8 分钟前', false),
    new DeviceItem('旧平板', '192.168.31.88', '已隐藏', 'Tablet', '离线', '昨天', true)
  ];

  private drawerItems: Array<DrawerItem> = [
    new DrawerItem('本地测试记录', '◷'),
    new DrawerItem('数据保存说明', '▤'),
    new DrawerItem('关于', 'i'),
    new DrawerItem('常见问题', '?')
  ];

  aboutToAppear() {
    this.refreshInitialNetworkSnapshot();
  }

  aboutToDisappear() {
    this.stopTestingTicker();
  }

  async refreshInitialNetworkSnapshot(): Promise<void> {
    this.snapshot = await this.readNetworkSnapshot();
    this.statusMessage = this.snapshot.ip === '--' ? '默认网络信息受限，可点击体检继续检测连通性' : `默认网络 ${this.snapshot.ip} 已就绪`;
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

      Text(this.settingOpen ? '设置' : '网络诊断')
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
          Text(this.snapshot.ssid === '--' ? '当前网络' : this.snapshot.ssid)
            .fontSize(24)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.snapshot.isWifiActive ? 'WiFi 已连接 · 网络健康监测中' : '未检测到 WiFi 连接')
            .fontSize(13)
            .fontColor('#D7E3FF')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Column({ space: 2 }) {
          Text(this.snapshot.rssi === 0 ? '--' : `${this.snapshot.rssi}`)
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
        InfoPill({ label: this.snapshot.band > 5000 ? '5G' : (this.snapshot.band > 0 ? '2.4G' : '频段 --'), color: AppColors.green })
        InfoPill({ label: this.getDownloadPillLabel(), color: '#F04F93' })
        InfoPill({ label: this.getUploadPillLabel(), color: '#20BFC6' })
        InfoPill({ label: `等级 ${this.snapshot.signalLevel}`, color: AppColors.orange })
      }

      Column({ space: 8 }) {
        Row() {
          this.NetworkPair('IP', this.snapshot.ip)
          this.NetworkPair('网关', this.snapshot.gateway)
        }
        Row() {
          this.NetworkPair('DNS', this.snapshot.dns)
          this.NetworkPair('MAC', this.snapshot.bssid)
        }
      }
      .width('100%')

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

        Text(this.checkState === 'checking' ? this.getSpeedProgressLabel() : '10 秒')
          .fontSize(12)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.checkState === 'checking' ? '#0D6B3F' : '#4A6559')
          .padding({ left: 10, right: 10, top: 6, bottom: 6 })
          .backgroundColor(this.checkState === 'checking' ? '#E2F6EA' : '#EEF4F1')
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
          Text(this.checkState === 'checking' ? '测速中' : (this.hasSpeedReport() ? '最近报告可用' : '等待开始'))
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

        Text(this.checkState === 'checking' ? '测试中' : (this.hasSpeedReport() ? '重新测速' : '开始测速'))
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
          .height(44)
          .padding({ left: 18, right: 18 })
          .textAlign(TextAlign.Center)
          .backgroundColor(this.checkState === 'checking' ? '#9BB8A9' : '#11884F')
          .borderRadius(22)
          .onClick(() => {
            this.runHealthCheck();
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
          Text(this.hasSpeedReport() ? this.getReportTimeLabel() : '完成 10 秒测速后生成')
            .fontSize(12)
            .fontColor('#7A8580')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Text(this.hasSpeedReport() ? this.getSpeedQualityLabel() : '未生成')
          .fontSize(12)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.hasSpeedReport() ? this.getSpeedQualityColor() : '#8A9590')
          .padding({ left: 10, right: 10, top: 6, bottom: 6 })
          .backgroundColor(this.hasSpeedReport() ? this.getSpeedQualityTint() : '#EEF3F0')
          .borderRadius(14)
      }
      .width('100%')

      if (this.hasSpeedReport()) {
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
            this.ReportMetric('下载数据', this.formatBytes(this.score.downloadBytes), this.formatDuration(this.score.downloadDurationMs))
            this.ReportMetric('上传数据', this.formatBytes(this.score.uploadBytes), this.formatDuration(this.score.uploadDurationMs))
          }
          .width('100%')
          .height(64)
        }
        .width('100%')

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
      if (this.checkState === 'checking') {
        Column({ space: 14 }) {
          this.LiveTestingIcon()
          Row({ space: 10 }) {
            this.LiveDownloadBadge()
            this.LiveUploadBadge()
          }
          Text(this.getSpeedPhaseText())
            .fontSize(13)
            .fontColor('#5F6B66')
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
            Text(this.checkState === 'success' ? '重新体检' : '开始体检')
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
        Text(this.checkState)
          .fontSize(12)
          .fontColor(this.checkState === 'error' ? '#E84D4F' : '#18B96B')
          .padding({ left: 10, right: 10, top: 5, bottom: 5 })
          .backgroundColor(this.checkState === 'error' ? '#FDECEC' : '#E8F6EE')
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
    Column({ space: 14 }) {
      this.ToolsIntroCard()
      this.ToolResultCard()
      this.ToolSection('网络层工具', '定位链路、端口与局域网问题', this.networkLayerTools)
      this.ToolSection('应用层工具', '验证 HTTP、连接可达性与多目标延迟', this.appLayerTools)
      this.ToolSection('系统工具', '查看本机网络与系统连接信息', this.systemTools)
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

      Text(`${this.networkLayerTools.length + this.appLayerTools.length + this.systemTools.length}`)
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
    Column({ space: 8 }) {
      Row() {
        Column({ space: 2 }) {
          Text(title)
            .fontSize(21)
            .fontWeight(FontWeight.Bold)
            .fontColor('#12251C')
          Text(caption)
            .fontSize(12)
            .fontColor('#7A8580')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Text(`${items.length} 项`)
          .fontSize(12)
          .fontColor('#8A9590')
          .padding({ left: 10, right: 10, top: 5, bottom: 5 })
          .backgroundColor('#EEF3F0')
          .borderRadius(14)
      }
      .width('100%')

      Column({ space: 8 }) {
        ForEach(this.getToolRowIndexes(items.length), (rowIndex: number) => {
          Row({ space: 8 }) {
            ForEach([0, 1], (columnIndex: number) => {
              if (rowIndex * 2 + columnIndex < items.length) {
                ToolCard({ item: items[rowIndex * 2 + columnIndex] })
                  .layoutWeight(1)
                  .height('100%')
                  .onClick(() => {
                    this.openTool(items[rowIndex * 2 + columnIndex]);
                  })
              } else {
                Blank()
                  .layoutWeight(1)
                  .height(78)
              }
            }, (columnIndex: number) => `${rowIndex}-${columnIndex}`)
          }
          .width('100%')
          .height(78)
        }, (rowIndex: number) => rowIndex.toString())
      }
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

  getToolRowIndexes(length: number): Array<number> {
    const rows: Array<number> = [];
    const rowCount: number = Math.ceil(length / 2);
    for (let index = 0; index < rowCount; index++) {
      rows.push(index);
    }
    return rows.length > 0 ? rows : [0];
  }

  @Builder
  DevicesPage() {
    Column({ space: 16 }) {
      Row() {
        SectionHeader({ title: '设备管理', caption: '识别我的设备、网关和历史设备' })
          .layoutWeight(1)
        Text('刷新')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppColors.primary)
          .height(36)
          .padding({ left: 14, right: 14 })
          .backgroundColor(AppColors.primarySoft)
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

      ForEach(this.devices, (item: DeviceItem) => {
        this.DeviceRow(item)
      }, (item: DeviceItem) => item.name + item.ip)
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
            .fontColor(item.status === '新发现' ? '#F6A623' : '#18B96B')
        }
        Text(`${item.ip} · ${item.vendor}`)
          .fontSize(12)
          .fontColor('#67736E')
        Text(`${item.mac} · ${item.lastSeen}`)
          .fontSize(11)
          .fontColor('#9AA3A0')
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
      this.ProfileMenu('关于网络诊断助手', '1.0.0', false)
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
          this.SettingRow(new SettingItem('关于', '网络诊断助手 1.0.0'), '')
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
          .backgroundColor(item <= this.snapshot.signalLevel ? '#FFFFFF' : '#7E9DFF')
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
    const latestSnapshot = await this.readNetworkSnapshot();
    this.snapshot = latestSnapshot;
    const nextDevices: Array<DeviceItem> = [];

    nextDevices.push(new DeviceItem(
      '本机设备',
      latestSnapshot.ip === '--' ? '待连接' : latestSnapshot.ip,
      latestSnapshot.bssid === '--' ? '随机化 MAC' : latestSnapshot.bssid,
      latestSnapshot.networkType,
      latestSnapshot.isWifiActive ? '我的设备' : '离线',
      '刚刚',
      true
    ));

    if (latestSnapshot.gateway !== '--') {
      nextDevices.push(new DeviceItem('默认网关', latestSnapshot.gateway, '网关地址', 'Router', '在线', '刚刚', true));
    }

    nextDevices.push(new DeviceItem('未知手机', '192.168.31.42', '已隐藏', '未知厂商', '新发现', '8 分钟前', false));
    nextDevices.push(new DeviceItem('旧平板', '192.168.31.88', '已隐藏', 'Tablet', '离线', '昨天', true));
    this.devices = nextDevices;
    this.addHistory('设备刷新', `发现 ${this.getOnlineDeviceCount()} 台在线设备`, '完成');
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
    this.snapshot = latestSnapshot;
    return `本机 IP ${latestSnapshot.ip}，网关 ${latestSnapshot.gateway}，DNS ${latestSnapshot.dns}，SSID ${latestSnapshot.ssid}，信号 ${latestSnapshot.rssi || '--'} dBm，网络状态：${latestSnapshot.networkType}。`;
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
    const dnsServer = latestSnapshot.dns === '--' ? '8.8.8.8' : latestSnapshot.dns;
    const sent = await this.sendUdpDnsProbe(dnsServer);
    if (!sent) {
      return `UDP 探测发送失败，目标 ${dnsServer}:53。请检查系统网络权限、DNS 地址和 UDP 出口策略。`;
    }
    return `UDP DNS 探测报文已发送到 ${dnsServer}:53。移动系统不保证应用层收到响应；若 DNS 解析工具同时失败，重点排查 UDP/53 或 DNS 服务。`;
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
    this.snapshot = latestSnapshot;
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
    this.snapshot = latestSnapshot;
    const baseIp = latestSnapshot.ip !== '--' ? latestSnapshot.ip : latestSnapshot.gateway;
    const parts = parseIPv4(baseIp);
    if (parts.length !== 4) {
      return [];
    }
    const prefix = `${parts[0]}.${parts[1]}.${parts[2]}`;
    const candidates: Array<string> = [];
    const suffixes: Array<number> = [1, 2, 10, 20, 50, 100, 101, 102, 150, 200, 254];
    suffixes.forEach((suffix: number) => {
      const ip = `${prefix}.${suffix}`;
      if (ip !== latestSnapshot.ip && candidates.indexOf(ip) < 0) {
        candidates.push(ip);
      }
    });
    if (latestSnapshot.gateway !== '--' && candidates.indexOf(latestSnapshot.gateway) < 0) {
      candidates.unshift(latestSnapshot.gateway);
    }
    return candidates;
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

  getBandwidthSummaryLabel(): string {
    if (this.score.downloadMbps <= 0 && this.score.uploadMbps <= 0) {
      return '下载 -- / 上传 --';
    }
    return `下载 ${this.formatMbps(this.score.downloadMbps)} / 上传 ${this.formatMbps(this.score.uploadMbps)}`;
  }

  getCurrentDownloadMbps(): number {
    return this.checkState === 'checking' ? this.liveDownloadMbps : this.score.downloadMbps;
  }

  getCurrentUploadMbps(): number {
    return this.checkState === 'checking' ? this.liveUploadMbps : this.score.uploadMbps;
  }

  getCurrentDownloadBytes(): number {
    return this.checkState === 'checking' ? this.liveDownloadBytes : this.score.downloadBytes;
  }

  getCurrentUploadBytes(): number {
    return this.checkState === 'checking' ? this.liveUploadBytes : this.score.uploadBytes;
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
    if (label === '一般') {
      return '#B57900';
    }
    return '#D94B4B';
  }

  getSpeedQualityTint(): string {
    const label = this.getSpeedQualityLabel();
    if (label === '优秀' || label === '良好') {
      return '#E5F6ED';
    }
    if (label === '一般') {
      return '#FFF3D6';
    }
    return '#FDECEC';
  }

  getSpeedReportConclusion(): string {
    if (this.score.downloadMbps <= 0 && this.score.uploadMbps <= 0) {
      return this.score.speedErrorMessage.length > 0 ? this.score.speedErrorMessage : '本次未获得有效上传/下载结果，请检查网络出口、代理或测速节点可达性。';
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

  getSpeedProgressLabel(): string {
    return `${Math.round(this.speedProgress)}% · ${this.formatDuration(this.liveElapsedMs)}`;
  }

  getSpeedTransferLabel(): string {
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
    if (this.hasSpeedReport() && this.checkState !== 'checking') {
      return true;
    }
    return this.getSpeedPhaseOrder(this.speedPhase) >= this.getSpeedPhaseOrder(phase);
  }

  getSpeedPhaseText(): string {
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
    return '点击开始后进行 10 秒分阶段测速';
  }

  resetLiveSpeed(): void {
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

  applyBandwidthProgress(progress: BandwidthProbeProgress): void {
    this.speedPhase = progress.phase;
    this.speedProgress = progress.progress;
    this.liveElapsedMs = progress.elapsedMs;
    this.liveDownloadBytes = progress.downloadBytes;
    this.liveUploadBytes = progress.uploadBytes;
    if (progress.downloadMbps > 0) {
      this.liveDownloadMbps = progress.downloadMbps;
    }
    if (progress.uploadMbps > 0) {
      this.liveUploadMbps = progress.uploadMbps;
    }
    if (progress.phase === 'download' && progress.downloadMbps > 0) {
      this.statusMessage = `下载测速中：${this.formatMbps(progress.downloadMbps)}`;
    } else if (progress.phase === 'upload' && progress.uploadMbps > 0) {
      this.statusMessage = `上传测速中：${this.formatMbps(progress.uploadMbps)}`;
    } else if (progress.phase === 'latency') {
      this.statusMessage = `正在连接 ${SPEED_TEST_NODE_NAME}...`;
    } else if (progress.phase === 'done') {
      this.statusMessage = `测速完成：${this.getBandwidthSummaryLabel()}`;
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

  async runHealthCheck(): Promise<void> {
    if (this.checkState === 'checking') {
      return;
    }
    this.checkState = 'checking';
    this.statusMessage = '正在读取网络信息...';
    this.score = new HealthScore();
    this.resetLiveSpeed();
    this.startTestingTicker();

    let nextSnapshot: NetworkSnapshot = new NetworkSnapshot();
    let snapshotLimited: boolean = false;
    try {
      nextSnapshot = await this.readNetworkSnapshot();
    } catch (error) {
      snapshotLimited = true;
      nextSnapshot.ssid = 'WiFi 信息受限';
      nextSnapshot.networkType = '网络能力受限';
      nextSnapshot.isWifiActive = false;
    }

    this.snapshot = nextSnapshot;
    this.statusMessage = `正在进行 ${SPEED_TEST_NODE_NAME} 10 秒测速...`;
    try {
      const nextScore: HealthScore = await this.calculateHealthScore(nextSnapshot);
      this.score = nextScore;
      this.liveDownloadMbps = nextScore.downloadMbps;
      this.liveUploadMbps = nextScore.uploadMbps;
      this.liveDownloadBytes = nextScore.downloadBytes;
      this.liveUploadBytes = nextScore.uploadBytes;
      this.liveElapsedMs = nextScore.testDurationMs;
      this.speedProgress = 100;
      this.speedPhase = 'done';

      if (nextScore.downloadMbps > 0 || nextScore.uploadMbps > 0) {
        this.checkState = nextSnapshot.isWifiActive ? 'success' : (snapshotLimited ? 'permissionLimited' : 'noWifi');
        this.statusMessage = snapshotLimited ? `网络信息受限，测速完成：${this.getBandwidthSummaryLabel()}` : `测速完成：${this.getBandwidthSummaryLabel()}`;
        this.addHistory('网络体检', nextScore.summary, this.checkState === 'success' ? '完成' : '受限');
      } else {
        this.checkState = snapshotLimited ? 'permissionLimited' : 'error';
        this.statusMessage = snapshotLimited ? `网络信息受限，${SPEED_TEST_NODE_NAME} 测速失败` : `${SPEED_TEST_NODE_NAME} 上传/下载测速失败，请检查网络或代理`;
        this.addHistory('网络体检', nextScore.summary, '测速失败');
      }
    } catch (error) {
      this.checkState = 'error';
      this.statusMessage = `${SPEED_TEST_NODE_NAME} 测速异常，请检查网络或代理`;
      this.addHistory('网络体检', '上传/下载测速异常，未能完成真实传输。', '测速失败');
    } finally {
      this.stopTestingTicker();
    }
  }

  async readNetworkSnapshot(): Promise<NetworkSnapshot> {
    return NetworkInfoService.readNetworkSnapshot();
  }

  async calculateHealthScore(snapshot: NetworkSnapshot): Promise<HealthScore> {
    const result: HealthScore = new HealthScore();
    const target = this.getSelectedHealthTarget();
    const bandwidth: BandwidthProbeResult = await this.measureBandwidth();
    result.latencyMs = bandwidth.latencyMs;
    result.jitterMs = bandwidth.jitterMs;
    result.downloadMbps = bandwidth.downloadMbps;
    result.uploadMbps = bandwidth.uploadMbps;
    result.downloadBytes = bandwidth.downloadBytes;
    result.uploadBytes = bandwidth.uploadBytes;
    result.downloadDurationMs = bandwidth.downloadDurationMs;
    result.uploadDurationMs = bandwidth.uploadDurationMs;
    result.testDurationMs = bandwidth.testDurationMs;
    result.testedAt = bandwidth.testedAt;
    result.speedNodeName = bandwidth.nodeName;
    result.speedErrorMessage = bandwidth.errorMessage;
    const speedScore: number = this.calculateBandwidthScore(bandwidth.downloadMbps, bandwidth.uploadMbps);
    const hasSpeed: boolean = bandwidth.downloadSuccess || bandwidth.uploadSuccess;

    if (!snapshot.isWifiActive) {
      result.networkScore = hasSpeed ? 58 : 40;
      result.speedScore = speedScore;
      result.signalScore = -1;
      result.deviceScore = 70;
      result.summary = hasSpeed ? `WiFi 信息不可用或未连接，但已通过 ${bandwidth.nodeName} 完成真实带宽测速：下载 ${this.formatMbps(bandwidth.downloadMbps)}，上传 ${this.formatMbps(bandwidth.uploadMbps)}，延迟 ${this.formatMs(bandwidth.latencyMs)}。` : `当前无法读取 WiFi 信息，${bandwidth.nodeName} 上传/下载测速也未成功。`;
      result.suggestions = hasSpeed ? [
        '模拟器或权限受限时 WiFi 字段可能显示为空，带宽结果来自默认网络出口。',
        bandwidth.uploadSuccess && bandwidth.downloadSuccess ? '上传和下载已分阶段完成真实 HTTP 传输，可在真机网络下再次对比。' : '单项测速失败时，多半是测速节点、代理出口或网络策略限制。'
      ] : ['请确认默认网络可访问当前测速节点。', '如果模拟器使用代理网络，建议真机复测上传/下载带宽。'];
      return result;
    }

    const signalScore: number = snapshot.rssi >= -50 ? 95 : (snapshot.rssi >= -60 ? 86 : (snapshot.rssi >= -70 ? 72 : 55));
    result.signalScore = signalScore;
    result.speedScore = speedScore;
    result.networkScore = Math.round((signalScore + (speedScore > 0 ? speedScore : 55)) / 2);
    result.deviceScore = 82;
    result.summary = `已连接 ${snapshot.ssid}，测速节点 ${bandwidth.nodeName}，下载 ${this.formatMbps(bandwidth.downloadMbps)}，上传 ${this.formatMbps(bandwidth.uploadMbps)}，延迟 ${this.formatMs(bandwidth.latencyMs)}，抖动 ${this.formatMs(bandwidth.jitterMs)}。`;
    result.suggestions = [
      signalScore < 70 ? '信号偏弱，建议靠近路由器或检查 AP 覆盖。' : '信号质量良好，可继续观察漫游稳定性。',
      speedScore < 70 ? '上传/下载带宽偏低，可切换网络或在真机上对比测速。' : '上传/下载吞吐表现稳定，可继续观察高峰期波动。',
      bandwidth.errorMessage.length > 0 ? bandwidth.errorMessage : `连通性诊断目标仍为 ${target.name}，可在设置里切换 DNS/TCP/HTTP 工具目标。`,
      '若需要周边 WiFi 信道分析，请授予相关权限并在真机上测试。'
    ];
    return result;
  }

  async measureHttpLatency(): Promise<number> {
    return HttpProbeService.measureLatency(this.httpTarget, 3000);
  }

  async measureBandwidth(): Promise<BandwidthProbeResult> {
    return HttpProbeService.measureBandwidth(
      SPEED_TEST_NODE_NAME,
      SPEED_TEST_DOWNLOAD_URL,
      SPEED_TEST_UPLOAD_URL,
      SPEED_TEST_DOWNLOAD_BYTES,
      SPEED_TEST_UPLOAD_BYTES,
      20000,
      (progress: BandwidthProbeProgress) => {
        this.applyBandwidthProgress(progress);
      },
      SPEED_TEST_DURATION_MS
    );
  }
}
