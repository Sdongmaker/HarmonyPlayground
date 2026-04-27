import { AppColors } from '../../theme/AppTheme';
import { NetworkSnapshot } from '../../models/AppModels';
import { NetworkInfoService } from '../../services/NetworkInfoService';
import { ToolPageShell } from '../../components/tools/ToolPageShell';
import { ResultStatGrid, ResultStatItem } from '../../components/tools/ResultStatGrid';
import { TerminalPanel } from '../../components/tools/TerminalPanel';
import { WarningNotice } from '../../components/tools/WarningNotice';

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
    this.logs = ['正在读取 Wi-Fi、IP、网关、DNS 和默认网络状态...'];
    try {
      this.snapshot = await NetworkInfoService.readNetworkSnapshot();
      this.status = '完成';
      this.logs = [
        `SSID: ${this.snapshot.ssid}`,
        `BSSID: ${this.snapshot.bssid}`,
        `IP: ${this.snapshot.ip}`,
        `Gateway: ${this.snapshot.gateway}`,
        `DNS: ${this.snapshot.dns}`,
        `Network: ${this.snapshot.networkType}`
      ];
    } catch (error) {
      this.status = '失败';
      this.logs = ['读取失败，请检查网络、Wi-Fi 和位置权限。'];
    }
  }

  build() {
    Column() {
      ToolPageShell({ title: '本机信息', subtitle: '读取当前设备网络状态', accentColor: '#6670D8' }) {
        WarningNotice({
          title: '权限说明',
          message: 'SSID、BSSID、RSSI 等 Wi-Fi 字段可能受位置和 Wi-Fi 权限限制；受限字段会显示为 --。',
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
            .fontColor(AppColors.primary)
            .padding({ left: 16, right: 16, top: 8, bottom: 8 })
            .backgroundColor(AppColors.primarySoft)
            .borderRadius(18)
            .onClick(() => {
              this.refresh();
            })
        }
        .width('100%')
        .padding(16)
        .backgroundColor(AppColors.surface)
        .borderRadius(20)

        ResultStatGrid({ items: this.buildStats() })
        TerminalPanel({ title: '网络快照', command: 'network info', logs: this.logs, accentColor: '#6670D8' })
      }
    }
    .width('100%')
    .height('100%')
  }

  buildStats(): Array<ResultStatItem> {
    return [
      new ResultStatItem('本机 IP', this.snapshot.ip, AppColors.blue),
      new ResultStatItem('网关', this.snapshot.gateway, AppColors.green),
      new ResultStatItem('信号', `${this.snapshot.rssi} dBm`, AppColors.orange),
      new ResultStatItem('链路速率', `${this.snapshot.linkSpeed} Mbps`, '#6670D8')
    ];
  }
}
