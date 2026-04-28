import { AppColors } from '../../theme/AppTheme';
import { PingProbeResult, buildPingSummary } from '../../models/NetworkToolModels';
import { TcpProbeService } from '../../services/TcpProbeService';
import { ToolPageShell } from '../../components/tools/ToolPageShell';
import { TargetInputCard } from '../../components/tools/TargetInputCard';
import { QuickChipRow } from '../../components/tools/QuickChipRow';
import { ResultStatGrid, ResultStatItem } from '../../components/tools/ResultStatGrid';
import { TerminalPanel } from '../../components/tools/TerminalPanel';
import { WarningNotice } from '../../components/tools/WarningNotice';
import { ToolLimitMessages } from '../../utils/ToolLimitMessages';

@Entry
@Component
struct PingToolPage {
  @State target: string = 'www.huawei.com';
  @State port: string = '443';
  @State running: boolean = false;
  @State sent: number = 0;
  @State received: number = 0;
  @State lossRate: number = 0;
  @State minMs: number = 0;
  @State avgMs: number = 0;
  @State maxMs: number = 0;
  @State logs: Array<string> = ['当前为 TCP 应用层连通性/延迟探测，不是系统 ICMP Ping。'];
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
    this.sent = 0;
    this.received = 0;
    this.lossRate = 0;
    this.minMs = 0;
    this.avgMs = 0;
    this.maxMs = 0;
    this.logs = [
      `tcping ${this.target}:${this.port}`,
      '说明：应用内只发起 TCP 端口连接采样，不执行系统 ICMP Ping。',
      '解读：失败表示该端口连接未成功，不代表主机完全不可达。'
    ];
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
        this.logs = this.logs.concat([item.success ? `seq=${index} tcp_connected time=${item.durationMs}ms address=${item.resolvedAddress}` : `seq=${index} tcp_failed ${item.errorMessage}`]);
      }
      const summary = buildPingSummary(results);
      this.sent = summary.sent;
      this.received = summary.received;
      this.lossRate = summary.lossRate;
      this.minMs = summary.minMs;
      this.avgMs = summary.avgMs;
      this.maxMs = summary.maxMs;
      this.logs = this.logs.concat([`attempts=${summary.sent} tcp_success=${summary.received} tcp_failed=${summary.lost} tcp_attempt_loss_rate=${summary.lossRate}% min/avg/max=${this.formatSummaryTiming(summary.received, summary.minMs, summary.avgMs, summary.maxMs)}`]);
      if (summary.received === 0) {
        this.logs = this.logs.concat(['所有应用层 TCP 连接尝试均失败；这不等同 ICMP Ping 失败，也不能单独判断主机完全不可达。', ToolLimitMessages.TCP_UNREACHABLE_ACTION]);
      }
    } catch (error) {
      this.logs = this.logs.concat(['应用层 TCP 探测失败，请检查目标、端口和网络权限；这不等同系统 ICMP Ping 结果。', ToolLimitMessages.TCP_UNREACHABLE_ACTION]);
    } finally {
      this.running = false;
    }
  }

  build() {
    Column() {
      ToolPageShell({ title: 'Ping', subtitle: '应用层 TCP 连通性/延迟采样', accentColor: '#1E88E5' }) {
        WarningNotice({ title: '非 ICMP Ping', message: ToolLimitMessages.PING + '失败只表示应用内 TCP 端口连接未成功，不能单独判断主机完全不可达或系统 ICMP Ping 失败。' + ToolLimitMessages.HTTP_FALLBACK, accentColor: '#1E88E5' })
        TargetInputCard({ title: '目标与 TCP 端口', placeholder: '主机或 IP', target: $target, showPort: true, port: $port })
        QuickChipRow({ items: this.quickTargets, accentColor: '#1E88E5', onSelect: (value: string) => {
          this.target = value;
        } })
        this.ActionButton('开始应用层探测')
        ResultStatGrid({ items: this.buildStats() })
        TerminalPanel({ title: this.running ? '运行中' : '结果', command: `tcping ${this.target}:${this.port}`, logs: this.logs, accentColor: '#1E88E5' })
      }
    }
    .width('100%')
    .height('100%')
  }

  buildStats(): Array<ResultStatItem> {
    return [
      new ResultStatItem('尝试', this.sent.toString(), AppColors.blue),
      new ResultStatItem('TCP 成功', this.received.toString(), AppColors.green),
      new ResultStatItem('TCP 丢包率', `${this.lossRate}%`, AppColors.orange),
      new ResultStatItem('最小耗时', this.formatDuration(this.minMs), '#1E88E5'),
      new ResultStatItem('平均耗时', this.formatDuration(this.avgMs), '#1E88E5'),
      new ResultStatItem('最大耗时', this.formatDuration(this.maxMs), '#1E88E5')
    ];
  }

  private formatDuration(value: number): string {
    return this.received > 0 ? `${value}ms` : '--';
  }

  private formatSummaryTiming(received: number, minMs: number, avgMs: number, maxMs: number): string {
    return received > 0 ? `${minMs}/${avgMs}/${maxMs}ms` : '--/--/--';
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
