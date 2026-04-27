import { AppColors } from '../../theme/AppTheme';
import { DnsService } from '../../services/DnsService';
import { TcpProbeService } from '../../services/TcpProbeService';
import { NetworkInfoService } from '../../services/NetworkInfoService';
import { ToolPageShell } from '../../components/tools/ToolPageShell';
import { TargetInputCard } from '../../components/tools/TargetInputCard';
import { ResultStatGrid, ResultStatItem } from '../../components/tools/ResultStatGrid';
import { TerminalPanel } from '../../components/tools/TerminalPanel';

@Entry
@Component
struct ConnectionTestToolPage {
  @State target: string = 'www.huawei.com';
  @State port: string = '443';
  @State running: boolean = false;
  @State dnsOk: string = '--';
  @State tcpOk: string = '--';
  @State networkOk: string = '--';
  @State logs: Array<string> = ['按默认网络、DNS、TCP 顺序检查可达性'];

  async run(): Promise<void> {
    if (this.running) {
      return;
    }
    this.running = true;
    this.logs = [`connect-test ${this.target}:${this.port}`];
    try {
      const hasNet = await NetworkInfoService.hasDefaultNet();
      this.networkOk = hasNet ? '可用' : '不可用';
      this.logs = this.logs.concat([`default network: ${this.networkOk}`]);
      const dns = await DnsService.resolveHost(this.target, 'A');
      this.dnsOk = dns.success ? '成功' : '失败';
      this.logs = this.logs.concat([`dns: ${this.dnsOk} ${dns.durationMs}ms`]);
      const tcp = await TcpProbeService.probe(this.target, Number(this.port), 3000);
      this.tcpOk = tcp.status === 'open' ? '可达' : '不可达';
      this.logs = this.logs.concat([`tcp: ${this.tcpOk} ${tcp.durationMs}ms`, this.tcpOk === '可达' ? '总结：目标访问链路可用' : '总结：目标端口不可达或被策略阻断']);
    } catch (error) {
      this.logs = this.logs.concat(['连接测试失败，请检查输入和网络权限。']);
    }
    this.running = false;
  }

  build() {
    Column() {
      ToolPageShell({ title: '连接测试', subtitle: '默认网络、DNS 与 TCP 分段检查', accentColor: '#20D6C5' }) {
        TargetInputCard({ title: '目标与端口', placeholder: '主机或 IP', target: $target, showPort: true, port: $port })
        this.ActionButton('开始测试')
        ResultStatGrid({ items: this.buildStats() })
        TerminalPanel({ title: this.running ? '测试中' : '测试结果', command: `connect-test ${this.target}:${this.port}`, logs: this.logs, accentColor: '#20D6C5' })
      }
    }
    .width('100%')
    .height('100%')
  }

  buildStats(): Array<ResultStatItem> {
    return [
      new ResultStatItem('默认网络', this.networkOk, AppColors.blue),
      new ResultStatItem('DNS', this.dnsOk, AppColors.green),
      new ResultStatItem('TCP', this.tcpOk, AppColors.orange),
      new ResultStatItem('端口', this.port, '#20D6C5')
    ];
  }

  @Builder
  ActionButton(label: string) {
    Text(this.running ? '测试中...' : label)
      .fontSize(16)
      .fontWeight(FontWeight.Bold)
      .fontColor('#FFFFFF')
      .width('100%')
      .height(48)
      .textAlign(TextAlign.Center)
      .backgroundColor(this.running ? AppColors.disabledText : '#20D6C5')
      .borderRadius(24)
      .onClick(() => {
        this.run();
      })
  }
}
