import { AppColors } from '../../theme/AppTheme';
import { LanScanService } from '../../services/LanScanService';
import { UdpProbeService } from '../../services/UdpProbeService';
import { ToolPageShell } from '../../components/tools/ToolPageShell';
import { TargetInputCard } from '../../components/tools/TargetInputCard';
import { QuickChipRow } from '../../components/tools/QuickChipRow';
import { TerminalPanel } from '../../components/tools/TerminalPanel';
import { WarningNotice } from '../../components/tools/WarningNotice';

@Entry
@Component
struct NetBiosToolPage {
  @State target: string = '192.168.1.1';
  @State port: string = '137';
  @State running: boolean = false;
  @State logs: Array<string> = ['UDP 137 无响应不代表目标不存在，可结合 TCP 139/445 辅助判断'];
  private quickTargets: Array<string> = ['192.168.1.1', '192.168.0.1', '255.255.255.255'];

  async run(): Promise<void> {
    if (this.running) {
      return;
    }
    this.running = true;
    this.logs = [`netbios-query ${this.target}`];
    try {
      const udp = await UdpProbeService.sendText(this.target, 137, 'NBSTAT');
      const devices = await LanScanService.scanHosts([this.target], [139, 445], 800);
      this.logs = this.logs.concat([
        `udp137: ${udp.status}`,
        udp.message,
        `smb: ${devices.length > 0 ? 'open' : 'closed/timeout'}`,
        'UDP 137 无响应不代表目标不存在；模拟器广播/局域网能力可能受限，建议真机同 Wi-Fi 验证。'
      ]);
    } catch (error) {
      this.logs = this.logs.concat(['NetBIOS 探测失败，请检查目标地址和网络权限。', '模拟器可能不支持 UDP 广播或局域网扫描，建议真机同 Wi-Fi 验证。']);
    } finally {
      this.running = false;
    }
  }

  build() {
    Column() {
      ToolPageShell({ title: 'NetBIOS 扫描', subtitle: '主机名发现与 SMB 辅助判断', accentColor: '#6370EA' }) {
        WarningNotice({ title: '结果说明', message: '未收到 UDP 137 响应不代表目标不存在；当前不解析完整 NetBIOS 名称表，仅做安全探测。模拟器无法准确代表真实局域网，建议真机同 Wi-Fi 验证。', accentColor: '#6370EA' })
        TargetInputCard({ title: '目标地址', placeholder: 'IP 或广播地址', target: $target, showPort: false, port: $port })
        QuickChipRow({ items: this.quickTargets, accentColor: '#6370EA', onSelect: (value: string) => {
          this.target = value;
        } })
        this.ActionButton('开始扫描')
        TerminalPanel({ title: this.running ? '扫描中' : '扫描结果', command: `netbios-query ${this.target}`, logs: this.logs, accentColor: '#6370EA' })
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  ActionButton(label: string) {
    Text(this.running ? '扫描中...' : label)
      .fontSize(16)
      .fontWeight(FontWeight.Bold)
      .fontColor('#FFFFFF')
      .width('100%')
      .height(48)
      .textAlign(TextAlign.Center)
      .backgroundColor(this.running ? AppColors.disabledText : '#6370EA')
      .borderRadius(12)
      .onClick(() => {
        this.run();
      })
  }
}
