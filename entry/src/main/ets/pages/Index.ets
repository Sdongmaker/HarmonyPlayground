import wifiManager from '@ohos.wifiManager';
import connection from '@ohos.net.connection';
import http from '@ohos.net.http';
import socket from '@ohos.net.socket';
import router from '@ohos.router';
import { DiagnosticRecord, DrawerItem, DeviceItem, HealthScore, NavTab, NetworkSnapshot, SettingItem, ToolItem } from '../models/AppModels';
import { AppColors } from '../theme/AppTheme';
import { InfoPill } from '../components/InfoPill';
import { ScoreCard } from '../components/ScoreCard';
import { SectionHeader } from '../components/SectionHeader';
import { ToolCard } from '../components/ToolCard';

function formatIPv4(address: number): string {
  if (address <= 0) {
    return '--';
  }
  return `${address & 0xFF}.${(address >> 8) & 0xFF}.${(address >> 16) & 0xFF}.${(address >> 24) & 0xFF}`;
}

function normalizeText(value: string | undefined): string {
  if (!value || value.length === 0 || value === '<unknown ssid>') {
    return '--';
  }
  return value.replace(/"/g, '');
}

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
  @State httpTarget: string = 'cn.bing.com';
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

  private tabs: Array<NavTab> = [
    new NavTab('健康', '⌁'),
    new NavTab('网络工具', '▦'),
    new NavTab('设备', '◎'),
    new NavTab('我的', '◌')
  ];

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
      this.CheckButton()
      this.ScoreGrid()
      this.DiagnosisCard()
    }
    .width('100%')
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
        InfoPill({ label: this.snapshot.linkSpeed > 0 ? `${this.snapshot.linkSpeed} Mbps` : '速率 --', color: '#F04F93' })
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
  CheckButton() {
    Column({ space: 10 }) {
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
          Text(this.checkState === 'checking' ? '检测中' : (this.checkState === 'success' ? '重新体检' : '开始体检'))
            .fontSize(30)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
          Text(this.checkState === 'checking' ? '正在读取网络能力' : '轻触扫描网络健康')
            .fontSize(12)
            .fontColor('#E4FFF0')
        }
        .width(146)
        .height(146)
        .justifyContent(FlexAlign.Center)
        .backgroundColor(this.checkState === 'checking' ? '#36C981' : '#18B96B')
        .borderRadius(73)
        .shadow({ radius: 18, color: '#5518B96B', offsetY: 8 })
        .scale({ x: this.checkState === 'checking' ? 0.96 : 1, y: this.checkState === 'checking' ? 0.96 : 1 })
        .onClick(() => {
          this.runHealthCheck();
        })
      }
      .height(230)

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
  ScoreGrid() {
    Column({ space: 10 }) {
      Row({ space: 10 }) {
        ScoreCard({ label: '网络', value: this.score.networkScore, color: AppColors.green, hint: '默认网络与连通状态' })
        ScoreCard({ label: '速度', value: this.score.speedScore, color: AppColors.blue, hint: 'HTTP 响应与延迟表现' })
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
    Column({ space: 18 }) {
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

      Text('9')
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
    Column({ space: 10 }) {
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
          Row({ space: 10 }) {
            ForEach([0, 1], (columnIndex: number) => {
              if (rowIndex * 2 + columnIndex < items.length) {
                ToolCard({ item: items[rowIndex * 2 + columnIndex] })
                  .onClick(() => {
                    this.openTool(items[rowIndex * 2 + columnIndex]);
                  })
              } else {
                Blank()
                  .layoutWeight(1)
                  .height(88)
              }
            }, (columnIndex: number) => `${rowIndex}-${columnIndex}`)
          }
          .width('100%')
          .height(88)
        }, (rowIndex: number) => rowIndex.toString())
      }
      .width('100%')
    }
    .width('100%')
  }

  openTool(item: ToolItem): void {
    if (!item.available || item.route.length === 0) {
      return;
    }
    try {
      router.pushUrl({ url: item.route });
    } catch (error) {
      this.toolResultTitle = '页面跳转失败';
      this.toolResultStatus = '请检查页面注册配置';
      this.toolResultDetail = item.route;
    }
  }

  getToolRowIndexes(length: number): Array<number> {
    if (length > 6) {
      return [0, 1, 2, 3];
    }
    if (length > 4) {
      return [0, 1, 2];
    }
    if (length > 2) {
      return [0, 1];
    }
    return [0];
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
          this.SettingRow(new SettingItem('HTTP 测试', this.httpTarget), 'httpTarget')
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
    const options: Array<string> = ['cn.bing.com', 'www.baidu.com', 'www.huawei.com'];
    const currentIndex = options.indexOf(this.httpTarget);
    this.httpTarget = options[(currentIndex + 1) % options.length];
    this.addHistory('设置更新', `HTTP 测试目标切换为 ${this.httpTarget}`, '已保存');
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

  async runHealthCheck(): Promise<void> {
    if (this.checkState === 'checking') {
      return;
    }
    this.checkState = 'checking';
    this.statusMessage = '正在读取 WiFi 与网络能力...';
    this.score = new HealthScore();

    try {
      const nextSnapshot: NetworkSnapshot = await this.readNetworkSnapshot();
      const nextScore: HealthScore = await this.calculateHealthScore(nextSnapshot);
      this.snapshot = nextSnapshot;
      this.score = nextScore;
      this.checkState = nextSnapshot.isWifiActive ? 'success' : 'noWifi';
      this.statusMessage = nextSnapshot.isWifiActive ? '体检完成，已生成网络建议' : '未连接 WiFi，部分能力受限';
      this.addHistory('网络体检', nextScore.summary, this.checkState === 'success' ? '完成' : '受限');
    } catch (error) {
      this.checkState = 'permissionLimited';
      this.statusMessage = '权限或设备能力受限，已进入降级模式';
      const fallbackScore: HealthScore = new HealthScore();
      fallbackScore.networkScore = 60;
      fallbackScore.speedScore = -1;
      fallbackScore.signalScore = -1;
      fallbackScore.deviceScore = 70;
      fallbackScore.summary = '当前无法完整读取 WiFi 信息，但仍可进行 HTTP 连通性测试。';
      fallbackScore.suggestions = ['请确认已授予 WiFi/位置权限。', '模拟器或部分设备可能不支持完整 WiFi 能力。'];
      this.score = fallbackScore;
      this.addHistory('网络体检', fallbackScore.summary, '受限');
    }
  }

  async readNetworkSnapshot(): Promise<NetworkSnapshot> {
    const result: NetworkSnapshot = new NetworkSnapshot();
    try {
      result.isWifiActive = wifiManager.isWifiActive();
    } catch (error) {
      result.isWifiActive = false;
    }

    if (result.isWifiActive) {
      try {
        const linkedInfo = await wifiManager.getLinkedInfo();
        result.ssid = normalizeText(linkedInfo.ssid);
        result.bssid = normalizeText(linkedInfo.bssid);
        result.rssi = linkedInfo.rssi ? linkedInfo.rssi : 0;
        result.band = linkedInfo.band ? linkedInfo.band : 0;
        result.linkSpeed = linkedInfo.linkSpeed ? linkedInfo.linkSpeed : 0;
        result.signalLevel = wifiManager.getSignalLevel(result.rssi, result.band);
      } catch (error) {
        result.ssid = 'WiFi 信息受限';
      }

      try {
        const ipInfo = wifiManager.getIpInfo();
        result.ip = formatIPv4(ipInfo.ipAddress);
        result.gateway = formatIPv4(ipInfo.gateway);
        if (ipInfo.primaryDns) {
          result.dns = formatIPv4(ipInfo.primaryDns);
        }
      } catch (error) {
        result.ip = '--';
      }
    }

    try {
      const netHandle = await connection.getDefaultNet();
      const capabilities = await connection.getNetCapabilities(netHandle);
      result.networkType = capabilities.bearerTypes && capabilities.bearerTypes.length > 0 ? '默认网络可用' : '默认网络';
    } catch (error) {
      result.networkType = '网络能力受限';
    }

    return result;
  }

  async calculateHealthScore(snapshot: NetworkSnapshot): Promise<HealthScore> {
    const result: HealthScore = new HealthScore();
    const latency: number = await this.measureHttpLatency();
    result.latencyMs = latency;

    if (!snapshot.isWifiActive) {
      result.networkScore = 40;
      result.speedScore = latency > 0 ? 55 : -1;
      result.signalScore = -1;
      result.deviceScore = 70;
      result.summary = '当前没有可用 WiFi 连接，已保留基础连通性检测能力。';
      result.suggestions = ['请连接 WiFi 后重新体检。', '也可以在设置中修改 HTTP 测试目标。'];
      return result;
    }

    const signalScore: number = snapshot.rssi >= -50 ? 95 : (snapshot.rssi >= -60 ? 86 : (snapshot.rssi >= -70 ? 72 : 55));
    const speedScore: number = latency <= 0 ? 70 : (latency < 180 ? 92 : (latency < 500 ? 78 : 58));
    result.signalScore = signalScore;
    result.speedScore = speedScore;
    result.networkScore = Math.round((signalScore + speedScore) / 2);
    result.deviceScore = 82;
    result.summary = `已连接 ${snapshot.ssid}，信号 ${snapshot.rssi} dBm，连通性延迟约 ${latency > 0 ? latency + 'ms' : '未知'}。`;
    result.suggestions = [
      signalScore < 70 ? '信号偏弱，建议靠近路由器或检查 AP 覆盖。' : '信号质量良好，可继续观察漫游稳定性。',
      speedScore < 70 ? 'HTTP 响应偏慢，建议检查 DNS 或网关负载。' : '连通性表现稳定，适合进行进一步测速。',
      '若需要周边 WiFi 信道分析，请授予相关权限并在真机上测试。'
    ];
    return result;
  }

  async measureHttpLatency(): Promise<number> {
    const request = http.createHttp();
    const startedAt: number = Date.now();
    try {
      await request.request(`https://${this.httpTarget}`, {
        method: http.RequestMethod.HEAD,
        connectTimeout: 3000,
        readTimeout: 3000
      });
      request.destroy();
      return Date.now() - startedAt;
    } catch (error) {
      try {
        request.destroy();
      } catch (destroyError) {
      }
      return 0;
    }
  }
}
