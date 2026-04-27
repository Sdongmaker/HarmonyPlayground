import { AppColors } from '../../theme/AppTheme';
import { DnsService } from '../../services/DnsService';
import { TcpProbeService } from '../../services/TcpProbeService';
import { NetworkInfoService } from '../../services/NetworkInfoService';
import { ToolPageShell } from '../../components/tools/ToolPageShell';
import { TargetInputCard } from '../../components/tools/TargetInputCard';
import { QuickChipRow } from '../../components/tools/QuickChipRow';
import { TerminalPanel } from '../../components/tools/TerminalPanel';
import { WarningNotice } from '../../components/tools/WarningNotice';

@Entry
@Component
struct TracerouteToolPage {
  @State target: string = 'www.huawei.com';
  @State port: string = '443';
  @State running: boolean = false;
  @State logs: Array<string> = ['当前为应用层分段诊断，不是真实 TTL 路由追踪'];
  private quickTargets: Array<string> = ['www.huawei.com', 'www.baidu.com', 'developer.huawei.com'];
  private quickPorts: Array<string> = ['80', '443', '8080'];

  async run(): Promise<void> {
    if (this.running) {
      return;
    }
    this.running = true;
    const portNumber = Number(this.port);
    this.logs = [`trace-app ${this.target}:${this.port}`];
    try {
      const snapshot = await NetworkInfoService.readNetworkSnapshot();
      this.logs = this.logs.concat([`1 local ${snapshot.ip} ${snapshot.networkType}`]);
      this.logs = this.logs.concat([`2 gateway ${snapshot.gateway}`]);
      const dns = await DnsService.resolveHost(this.target, 'A');
      const address = dns.records.length > 0 ? dns.records[0].value : '--';
      this.logs = this.logs.concat([`3 dns ${address} ${dns.durationMs}ms`]);
      const tcp = await TcpProbeService.probe(this.target, portNumber, 3000);
      this.logs = this.logs.concat([`4 tcp ${tcp.status} ${tcp.durationMs}ms`]);
      this.logs = this.logs.concat([tcp.status === 'open' ? '诊断结果：目标应用端口可达' : '诊断结果：目标端口不可达或超时']);
    } catch (error) {
      this.logs = this.logs.concat(['分段诊断失败，请检查网络状态。']);
    }
    this.running = false;
  }

  build() {
    Column() {
      ToolPageShell({ title: 'Traceroute', subtitle: '应用层分段诊断', accentColor: '#9C27B0' }) {
        WarningNotice({ title: '非真实路由追踪', message: '当前不会修改 TTL 获取每跳路由，仅展示本机、网关、DNS、TCP 的分段诊断结果。', accentColor: '#9C27B0' })
        TargetInputCard({ title: '目标与端口', placeholder: '主机或 IP', target: $target, showPort: true, port: $port })
        QuickChipRow({ items: this.quickTargets, accentColor: '#9C27B0', onSelect: (value: string) => {
          this.target = value;
        } })
        QuickChipRow({ items: this.quickPorts, accentColor: '#9C27B0', onSelect: (value: string) => {
          this.port = value;
        } })
        this.ActionButton('开始诊断')
        TerminalPanel({ title: this.running ? '诊断中' : '诊断结果', command: `trace-app ${this.target}:${this.port}`, logs: this.logs, accentColor: '#9C27B0' })
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  ActionButton(label: string) {
    Text(this.running ? '诊断中...' : label)
      .fontSize(16)
      .fontWeight(FontWeight.Bold)
      .fontColor('#FFFFFF')
      .width('100%')
      .height(48)
      .textAlign(TextAlign.Center)
      .backgroundColor(this.running ? AppColors.disabledText : '#9C27B0')
      .borderRadius(12)
      .onClick(() => {
        this.run();
      })
  }
}
