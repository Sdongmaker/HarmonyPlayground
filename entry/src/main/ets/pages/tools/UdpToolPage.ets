import { AppColors } from '../../theme/AppTheme';
import { UdpProbeService } from '../../services/UdpProbeService';
import { ToolPageShell } from '../../components/tools/ToolPageShell';
import { TargetInputCard } from '../../components/tools/TargetInputCard';
import { QuickChipRow } from '../../components/tools/QuickChipRow';
import { ResultStatGrid, ResultStatItem } from '../../components/tools/ResultStatGrid';
import { TerminalPanel } from '../../components/tools/TerminalPanel';
import { WarningNotice } from '../../components/tools/WarningNotice';
import { ToolLimitMessages } from '../../utils/ToolLimitMessages';

@Entry
@Component
struct UdpToolPage {
  @State target: string = '223.5.5.5';
  @State port: string = '53';
  @State running: boolean = false;
  @State sendStatus: string = '未发送';
  @State targetStatus: string = '目标状态未知';
  @State responseStatus: string = '未接收响应';
  @State duration: number = 0;
  @State resultTarget: string = '223.5.5.5';
  @State resultPort: string = '53';
  @State logs: Array<string> = ['UDP 无连接，发送成功不等于目标可达或有响应'];
  private quickTargets: Array<string> = ['223.5.5.5', '119.29.29.29', '8.8.8.8', '192.168.1.1'];
  private quickPorts: Array<string> = ['53', '123', '137', '161', '500'];

  async run(): Promise<void> {
    if (this.running) {
      return;
    }
    const normalizedTarget = this.target.trim();
    const portNumber = Number(this.port);
    if (normalizedTarget.length === 0) {
      this.sendStatus = '目标无效';
      this.targetStatus = '未发送';
      this.responseStatus = '未接收响应';
      this.duration = 0;
      this.resultTarget = '--';
      this.resultPort = this.port;
      this.logs = [
        '目标无效，请输入主机名或 IP 地址。',
        `system_limit: ${this.udpLimitSummary()}`,
        `next_step: ${ToolLimitMessages.UDP_LIMITED_ACTION}`
      ];
      return;
    }
    if (!Number.isInteger(portNumber) || portNumber <= 0 || portNumber > 65535) {
      this.sendStatus = '端口无效';
      this.targetStatus = '未发送';
      this.responseStatus = '未接收响应';
      this.duration = 0;
      this.resultTarget = normalizedTarget;
      this.resultPort = this.port;
      this.logs = [
        '端口无效，请输入 1-65535 范围内的端口。',
        `system_limit: ${this.udpLimitSummary()}`,
        `next_step: ${ToolLimitMessages.UDP_LIMITED_ACTION}`
      ];
      return;
    }
    this.running = true;
    this.sendStatus = '发送中';
    this.targetStatus = '等待系统返回';
    this.responseStatus = '未接收响应';
    this.duration = 0;
    this.resultTarget = normalizedTarget;
    this.resultPort = `${portNumber}`;
    this.logs = [
      `udp-send ${normalizedTarget}:${portNumber}`,
      'note: 发送成功不等于目标可达或有响应'
    ];
    const startedAt = Date.now();
    try {
      const result = portNumber === 53 ? await UdpProbeService.sendDnsProbe(normalizedTarget, 'www.huawei.com') : await UdpProbeService.sendText(normalizedTarget, portNumber);
      this.sendStatus = result.sent ? '发送调用成功' : '发送调用失败';
      this.targetStatus = result.sent ? '可达性未知' : '未确认发送';
      this.responseStatus = '未接收响应';
      this.duration = result.durationMs;
      this.resultTarget = result.host;
      this.resultPort = `${result.port}`;
      this.logs = [
        `target: ${result.host}`,
        `port: ${result.port}`,
        `payload: ${result.payloadLabel}`,
        `send_result: ${result.status}`,
        `duration: ${result.durationMs}ms`,
        'response: not captured',
        'conclusion: 发送成功不等于目标可达或有响应，端口开放状态未知',
        result.message,
        `system_limit: ${this.udpLimitSummary()}`,
        `next_step: ${ToolLimitMessages.UDP_LIMITED_ACTION}`
      ];
    } catch (error) {
      this.sendStatus = '发送调用异常';
      this.targetStatus = '可达性未知';
      this.responseStatus = '未接收响应';
      this.duration = Date.now() - startedAt;
      this.resultTarget = normalizedTarget;
      this.resultPort = `${portNumber}`;
      this.logs = [
        `target: ${normalizedTarget}`,
        `port: ${portNumber}`,
        'send_result: exception',
        `duration: ${this.duration}ms`,
        'UDP 发送失败，请检查地址、端口和网络权限。',
        `system_limit: ${this.udpLimitSummary()}`,
        `next_step: ${ToolLimitMessages.UDP_LIMITED_ACTION}`
      ];
    } finally {
      this.running = false;
    }
  }

  build() {
    Column() {
      ToolPageShell({ title: 'UDP 探测', subtitle: '发送 UDP 报文并展示不确定性', accentColor: '#30C75A' }) {
        WarningNotice({ title: '能力边界', message: ToolLimitMessages.UDP + ToolLimitMessages.VERIFY_ON_DEVICE, accentColor: '#30C75A' })
        TargetInputCard({ title: '目标与端口', placeholder: '主机或 IP', target: $target, showPort: true, port: $port })
        QuickChipRow({ items: this.quickTargets, accentColor: '#30C75A', onSelect: (value: string) => {
          this.target = value;
        } })
        QuickChipRow({ items: this.quickPorts, accentColor: '#30C75A', onSelect: (value: string) => {
          this.port = value;
        } })
        this.ActionButton('发送 UDP')
        ResultStatGrid({ items: this.buildStats() })
        WarningNotice({ title: '发送结果判读', message: this.udpLimitSummary(), accentColor: '#30C75A' })
        WarningNotice({ title: '下一步建议', message: ToolLimitMessages.UDP_LIMITED_ACTION, accentColor: '#30C75A' })
        TerminalPanel({ title: this.running ? '发送中' : '结果', command: `udp-send ${this.target}:${this.port}`, logs: this.logs, accentColor: '#30C75A' })
      }
    }
    .width('100%')
    .height('100%')
  }

  buildStats(): Array<ResultStatItem> {
    const statusColor = this.sendStatus === '发送调用成功' ? AppColors.green : this.sendStatus === '未发送' ? '#A7ABB4' : AppColors.orange;
    return [
      new ResultStatItem('发送结果', this.sendStatus, statusColor),
      new ResultStatItem('目标', this.resultTarget, '#30C75A'),
      new ResultStatItem('端口', this.resultPort, AppColors.purple),
      new ResultStatItem('耗时', `${this.duration}ms`, AppColors.blue),
      new ResultStatItem('响应', this.responseStatus, AppColors.orange),
      new ResultStatItem('结论', this.targetStatus, AppColors.orange)
    ];
  }

  udpLimitSummary(): string {
    return '系统只能确认 UDP send 调用是否完成；本页面不接收或解析 UDP 回包，发送成功不等于目标可达、有响应或端口开放。';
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
      .borderRadius(12)
      .onClick(() => {
        this.run();
      })
  }
}
