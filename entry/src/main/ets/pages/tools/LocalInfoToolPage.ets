import { AppColors } from '../../theme/AppTheme';
import { NetworkSnapshot } from '../../models/AppModels';
import { NetworkInfoService, describeWifiSignalStrength, WifiSignalDescription } from '../../services/NetworkInfoService';
import { ToolPageShell } from '../../components/tools/ToolPageShell';
import { ResultStatGrid, ResultStatItem } from '../../components/tools/ResultStatGrid';
import { TerminalPanel } from '../../components/tools/TerminalPanel';
import { WarningNotice } from '../../components/tools/WarningNotice';
import { ToolLimitMessages } from '../../utils/ToolLimitMessages';
import { formatSnapshotUpdatedAt } from '../../utils/TimeFormat';

@Entry
@Component
struct LocalInfoToolPage {
  @State snapshot: NetworkSnapshot = new NetworkSnapshot();
  @State status: string = '等待读取';
  @State logs: Array<string> = ['点击刷新读取当前网络信息'];

  aboutToAppear() {
    this.refresh();
  }

  async refresh(): Promise<void> {
    this.status = '读取中';
    this.logs = ['正在读取 Wi-Fi、IPv4/IPv6、网关、DNS、默认网络和网络类型...'];
    try {
      this.snapshot = await NetworkInfoService.readNetworkSnapshot();
      this.status = '完成';
      this.logs = [
        `更新时间: ${this.formatSnapshotTime()}`,
        `SSID: ${this.snapshot.ssid}`,
        `BSSID: ${this.snapshot.bssid}`,
        `Signal: ${this.formatSignalDetail()}`,
        `IPv4: ${this.snapshot.ip}`,
        `IPv6: ${this.formatIpv6Snapshot()}`,
        `Gateway: ${this.snapshot.gateway}`,
        `IPv4 DNS: ${this.formatDnsList(this.snapshot.ipv4DnsList)}`,
        `IPv6 DNS: ${this.formatDnsList(this.snapshot.ipv6DnsList)}`,
        `Network Type: ${this.formatNetworkType()}`,
        `Network Type Source: ${this.formatNetworkTypeSource()}`,
        `Default Net: ${this.snapshot.hasDefaultNet ? '系统确认可用' : '系统未确认/不可用'}`,
        `Interface: ${this.snapshot.interfaceName}`,
        this.snapshot.networkSource.length > 0 ? `Source: ${this.snapshot.networkSource}` : '',
        this.snapshot.limitationMessage.length > 0 ? `Limit: ${this.snapshot.limitationMessage}` : '',
        this.snapshot.ip === '--' || this.snapshot.ssid === '--' || this.snapshot.ssid === 'WiFi 信息受限' ? ToolLimitMessages.PERMISSION_LIMITED_ACTION : ''
      ].filter((item: string) => item.length > 0);
    } catch (error) {
      this.status = '失败';
      this.logs = ['读取失败，请检查网络、Wi-Fi 和位置权限。', ToolLimitMessages.PERMISSION_LIMITED_ACTION];
    }
  }

  build() {
    Column() {
      ToolPageShell({ title: '本机信息', subtitle: '读取当前设备网络状态', accentColor: '#6670D8' }) {
        WarningNotice({
          title: '能力边界',
          message: ToolLimitMessages.LOCAL_INFO + '网络类型优先按 NetCapabilities.bearerTypes 展示；系统未返回时只展示系统未返回/受限，模拟器 NAT 仅标记疑似宿主机网络并建议真机复测。信号强度只在系统返回 RSSI 时按阈值解释为很强/良好/一般/较弱，dBm 也只随 RSSI 一起展示；未返回时显示系统未返回/受限，不用链路速率或 Wi-Fi 状态猜测。IPv6 地址与 IPv4/IPv6 DNS 只按系统 API 返回值展示，未返回时显示系统未返回/受限。' + ToolLimitMessages.COMMON_BOUNDARY,
          accentColor: '#6670D8'
        })

        Row() {
          Text(this.status)
            .fontSize(14)
            .fontWeight(FontWeight.Bold)
            .fontColor('#6670D8')
            .layoutWeight(1)
          Text('刷新')
            .fontSize(14)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
            .padding({ left: 16, right: 16, top: 8, bottom: 8 })
            .backgroundColor('#6670D8')
            .borderRadius(12)
            .onClick(() => {
              this.refresh();
            })
        }
        .width('100%')
        .padding(14)
        .backgroundColor('#25272C')
        .borderRadius(18)
        .border({ width: 1, color: '#363940' })

        ResultStatGrid({ items: this.buildStats() })
        TerminalPanel({ title: '网络快照', command: 'network info', logs: this.logs, accentColor: '#6670D8' })
      }
    }
    .width('100%')
    .height('100%')
  }

  buildStats(): Array<ResultStatItem> {
    return [
      new ResultStatItem('网络类型', this.formatNetworkType(), '#6670D8'),
      new ResultStatItem('IPv4', this.snapshot.ip, AppColors.blue),
      new ResultStatItem('IPv6', this.formatIpv6Snapshot(), '#8D76F2'),
      new ResultStatItem('网关', this.snapshot.gateway, AppColors.green),
      new ResultStatItem('IPv4 DNS', this.formatDnsList(this.snapshot.ipv4DnsList), '#20BFC6'),
      new ResultStatItem('IPv6 DNS', this.formatDnsList(this.snapshot.ipv6DnsList), '#35B957'),
      new ResultStatItem('更新时间', this.formatSnapshotTime(), '#E1B24A'),
      new ResultStatItem('网卡', this.snapshot.interfaceName, '#52A7E8'),
      new ResultStatItem('信号', this.formatRssi(), AppColors.orange),
      new ResultStatItem('链路速率', this.formatLinkSpeed(), '#6670D8')
    ];
  }

  formatNetworkType(): string {
    return this.snapshot.networkType.length === 0 ? '系统未返回/受限' : this.snapshot.networkType;
  }

  formatNetworkTypeSource(): string {
    return this.snapshot.networkTypeSource.length === 0 ? '系统未返回/受限' : this.snapshot.networkTypeSource;
  }

  formatIpv6Snapshot(): string {
    return this.snapshot.ipv6 === '--' || this.snapshot.ipv6.length === 0 ? '系统未返回/受限' : this.snapshot.ipv6;
  }

  formatDnsList(values: Array<string>): string {
    return values.length > 0 ? values.join(', ') : '系统未返回/受限';
  }

  formatDnsSnapshot(): string {
    if (this.snapshot.dnsList.length > 0) {
      return this.snapshot.dnsList.join(', ');
    }
    return this.snapshot.dns === '--' || this.snapshot.dns.length === 0 ? '系统未返回/受限' : this.snapshot.dns;
  }

  formatRssi(): string {
    const signal: WifiSignalDescription = describeWifiSignalStrength(this.snapshot.rssi);
    if (!signal.hasRssi) {
      return signal.label;
    }
    return `${signal.label}（${signal.rssiText}）`;
  }

  formatSignalDetail(): string {
    const signal: WifiSignalDescription = describeWifiSignalStrength(this.snapshot.rssi);
    if (!signal.hasRssi) {
      return signal.detail;
    }
    return `${signal.label}（${signal.rssiText}，${signal.detail}）`;
  }

  formatLinkSpeed(): string {
    return this.snapshot.linkSpeed === 0 ? '--' : `${this.snapshot.linkSpeed} Mbps`;
  }

  formatSnapshotTime(): string {
    return formatSnapshotUpdatedAt(this.snapshot.updatedAt);
  }
}
