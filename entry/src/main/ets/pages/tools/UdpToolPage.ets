import { AppColors } from '../../theme/AppTheme';
import { UdpProbeService } from '../../services/UdpProbeService';
import { ToolPageShell } from '../../components/tools/ToolPageShell';
import { TargetInputCard } from '../../components/tools/TargetInputCard';
import { QuickChipRow } from '../../components/tools/QuickChipRow';
import { TerminalPanel } from '../../components/tools/TerminalPanel';
import { WarningNotice } from '../../components/tools/WarningNotice';

@Entry
@Component
struct UdpToolPage {
  @State target: string = '223.5.5.5';
  @State port: string = '53';
  @State running: boolean = false;
  @State logs: Array<string> = ['UDP 无连接，发送成功不代表端口开放'];
  private quickTargets: Array<string> = ['223.5.5.5', '119.29.29.29', '8.8.8.8', '192.168.1.1'];
  private quickPorts: Array<string> = ['53', '123', '137', '161', '500'];

  async run(): Promise<void> {
    if (this.running) {
      return;
    }
    this.running = true;
    const portNumber = Number(this.port);
    this.logs = [`udp-send ${this.target}:${this.port}`];
    try {
      const result = portNumber === 53 ? await UdpProbeService.sendDnsProbe(this.target, 'www.huawei.com') : await UdpProbeService.sendText(this.target, portNumber);
      this.logs = this.logs.concat([
        `target: ${result.host}:${result.port}`,
        `payload: ${result.payloadLabel}`,
        `status: ${result.status}`,
        `duration: ${result.durationMs}ms`,
        result.message
      ]);
    } catch (error) {
      this.logs = this.logs.concat(['UDP 发送失败，请检查地址、端口和网络权限。']);
    }
    this.running = false;
  }

  build() {
    Column() {
      ToolPageShell({ title: 'UDP 探测', subtitle: '发送 UDP 报文并展示不确定性', accentColor: '#30C75A' }) {
        WarningNotice({ title: 'UDP 说明', message: 'UDP 发送成功不代表对方收到，也不代表端口开放；无响应不代表目标不存在。', accentColor: '#30C75A' })
        TargetInputCard({ title: '目标与端口', placeholder: '主机或 IP', target: $target, showPort: true, port: $port })
        QuickChipRow({ items: this.quickTargets, accentColor: '#30C75A', onSelect: (value: string) => {
          this.target = value;
        } })
        QuickChipRow({ items: this.quickPorts, accentColor: '#30C75A', onSelect: (value: string) => {
          this.port = value;
        } })
        this.ActionButton('发送 UDP')
        TerminalPanel({ title: this.running ? '发送中' : '结果', command: `udp-send ${this.target}:${this.port}`, logs: this.logs, accentColor: '#30C75A' })
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  ActionButton(label: string) {
    Text(this.running ? '发送中...' : label)
      .fontSize(16)
      .fontWeight(FontWeight.Bold)
      .fontColor('#FFFFFF')
      .width('100%')
      .height(48)
      .textAlign(TextAlign.Center)
      .backgroundColor(this.running ? AppColors.disabledText : '#30C75A')
      .borderRadius(24)
      .onClick(() => {
        this.run();
      })
  }
}
