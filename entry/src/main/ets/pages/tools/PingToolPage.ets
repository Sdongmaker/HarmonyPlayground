import { AppColors } from '../../theme/AppTheme';
import { PingProbeResult, buildPingSummary } from '../../models/NetworkToolModels';
import { TcpProbeService } from '../../services/TcpProbeService';
import { ToolPageShell } from '../../components/tools/ToolPageShell';
import { TargetInputCard } from '../../components/tools/TargetInputCard';
import { QuickChipRow } from '../../components/tools/QuickChipRow';
import { ResultStatGrid, ResultStatItem } from '../../components/tools/ResultStatGrid';
import { TerminalPanel } from '../../components/tools/TerminalPanel';
import { WarningNotice } from '../../components/tools/WarningNotice';

@Entry
@Component
struct PingToolPage {
  @State target: string = 'www.huawei.com';
  @State port: string = '443';
  @State running: boolean = false;
  @State sent: number = 0;
  @State received: number = 0;
  @State lossRate: number = 0;
  @State avgMs: number = 0;
  @State logs: Array<string> = ['当前为 TCP 应用层 Ping 替代探测'];
  private quickTargets: Array<string> = ['www.huawei.com', 'www.baidu.com', '223.5.5.5', '1.1.1.1'];

  async run(): Promise<void> {
    if (this.running) {
      return;
    }
    const portNumber = Number(this.port);
    if (!Number.isInteger(portNumber) || portNumber <= 0 || portNumber > 65535) {
      this.logs = ['端口无效，请输入 1-65535 范围内的端口。'];
      return;
    }
    this.running = true;
    this.logs = [`tcping ${this.target}:${this.port}`, '说明：这是 TCP 应用层探测，不等同 ICMP Ping。'];
    const results: Array<PingProbeResult> = [];
    try {
      for (let index = 1; index <= 4; index++) {
        const probe = await TcpProbeService.probe(this.target, portNumber, 3000);
        const item = new PingProbeResult();
        item.sequence = index;
        item.target = this.target;
        item.resolvedAddress = probe.resolvedAddress;
        item.durationMs = probe.durationMs;
        item.success = probe.status === 'open';
        item.errorMessage = probe.errorMessage;
        results.push(item);
        this.logs = this.logs.concat([item.success ? `seq=${index} time=${item.durationMs}ms address=${item.resolvedAddress}` : `seq=${index} failed ${item.errorMessage}`]);
      }
      const summary = buildPingSummary(results, 4);
      this.sent = summary.sent;
      this.received = summary.received;
      this.lossRate = summary.lossRate;
      this.avgMs = summary.avgMs;
      this.logs = this.logs.concat([`sent=${summary.sent} received=${summary.received} loss=${summary.lossRate}% min/avg/max=${summary.minMs}/${summary.avgMs}/${summary.maxMs}ms`]);
      if (summary.received === 0) {
        this.logs = this.logs.concat(['全部失败可能是目标端口未开放、防火墙拦截或模拟器网络策略限制；请先验证 DNS/HTTP GET。']);
      }
    } catch (error) {
      this.logs = this.logs.concat(['Ping 替代探测失败，请检查目标、端口和网络权限。', '模拟器不提供真实 ICMP 环境，TCP 探测结果请在真机网络下复测。']);
    } finally {
      this.running = false;
    }
  }

  build() {
    Column() {
      ToolPageShell({ title: 'Ping', subtitle: '应用层连通性延迟采样', accentColor: '#1E88E5' }) {
        WarningNotice({ title: '非 ICMP Ping', message: 'HarmonyOS 应用侧不直接执行系统 ping，当前使用 TCP 443 等端口连接耗时替代采样；模拟器结果可能受端口和网络策略影响。', accentColor: '#1E88E5' })
        TargetInputCard({ title: '目标与端口', placeholder: '主机或 IP', target: $target, showPort: true, port: $port })
        QuickChipRow({ items: this.quickTargets, accentColor: '#1E88E5', onSelect: (value: string) => {
          this.target = value;
        } })
        this.ActionButton('开始 Ping')
        ResultStatGrid({ items: this.buildStats() })
        TerminalPanel({ title: this.running ? '运行中' : '结果', command: `tcping ${this.target}:${this.port}`, logs: this.logs, accentColor: '#1E88E5' })
      }
    }
    .width('100%')
    .height('100%')
  }

  buildStats(): Array<ResultStatItem> {
    return [
      new ResultStatItem('发送', this.sent.toString(), AppColors.blue),
      new ResultStatItem('成功', this.received.toString(), AppColors.green),
      new ResultStatItem('丢失率', `${this.lossRate}%`, AppColors.orange),
      new ResultStatItem('平均', `${this.avgMs}ms`, '#1E88E5')
    ];
  }

  @Builder
  ActionButton(label: string) {
    Text(this.running ? '运行中...' : label)
      .fontSize(16)
      .fontWeight(FontWeight.Bold)
      .fontColor('#FFFFFF')
      .width('100%')
      .height(48)
      .textAlign(TextAlign.Center)
      .backgroundColor(this.running ? AppColors.disabledText : '#1E88E5')
      .borderRadius(12)
      .onClick(() => {
        this.run();
      })
  }
}
