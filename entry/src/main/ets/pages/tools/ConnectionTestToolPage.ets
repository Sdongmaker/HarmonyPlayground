import { AppColors } from '../../theme/AppTheme';
import { DnsService } from '../../services/DnsService';
import { TcpProbeService } from '../../services/TcpProbeService';
import { HttpProbeService } from '../../services/HttpProbeService';
import { NetworkInfoService } from '../../services/NetworkInfoService';
import { ToolPageShell } from '../../components/tools/ToolPageShell';
import { TargetInputCard } from '../../components/tools/TargetInputCard';
import { QuickChipRow } from '../../components/tools/QuickChipRow';
import { ResultStatGrid, ResultStatItem } from '../../components/tools/ResultStatGrid';
import { DnsRecord } from '../../models/NetworkToolModels';
import { TerminalPanel } from '../../components/tools/TerminalPanel';
import { WarningNotice } from '../../components/tools/WarningNotice';
import { ToolLimitMessages } from '../../utils/ToolLimitMessages';

class ConnectionStepState {
  label: string = '';
  layer: string = '';
  status: string = '待测试';
  durationText: string = '--';
  reason: string = '--';
  advice: string = '点击开始测试';
  detail: string = '--';
  color: string = AppColors.primary;

  constructor(label: string, layer: string, color: string, advice: string) {
    this.label = label;
    this.layer = layer;
    this.color = color;
    this.advice = advice;
  }
}

@Entry
@Component
struct ConnectionTestToolPage {
  @State target: string = 'www.huawei.com';
  @State port: string = '443';
  @State running: boolean = false;
  @State failureLayer: string = '--';
  @State summary: string = '等待测试';
  @State steps: Array<ConnectionStepState> = [
    new ConnectionStepState('默认网络', '网络入口', AppColors.blue, '确认系统默认网络可用后继续 DNS 解析'),
    new ConnectionStepState('DNS', '域名解析', AppColors.green, '解析目标地址后继续 TCP 连接'),
    new ConnectionStepState('TCP', '端口连通', AppColors.orange, '端口可达后继续 HTTP 请求'),
    new ConnectionStepState('HTTP', '应用请求', '#20D6C5', '验证目标站点真实 HTTP 响应')
  ];
  @State logs: Array<string> = ['按默认网络 -> DNS -> TCP -> HTTP 四步定位失败层'];
  private quickTargets: Array<string> = ['www.huawei.com', 'www.baidu.com', 'developer.huawei.com'];
  private quickPorts: Array<string> = ['80', '443', '8080'];
  private tcpTimeoutMs: number = 3000;
  private httpTimeoutMs: number = 8000;

  async run(): Promise<void> {
    if (this.running) {
      return;
    }
    const targetHost = this.target.trim();
    if (targetHost.length === 0) {
      this.summary = '目标无效';
      this.failureLayer = '输入';
      this.resetSteps();
      this.logs = ['请输入主机名、IP 或 URL。'];
      return;
    }
    const portNumber = this.getValidatedPort();
    if (portNumber < 1) {
      this.summary = '端口无效';
      this.failureLayer = '输入';
      this.resetSteps();
      this.logs = ['端口无效，请输入 1-65535 范围内的端口。'];
      return;
    }
    this.target = targetHost;
    this.port = `${portNumber}`;
    this.running = true;
    this.failureLayer = '--';
    this.summary = '测试中';
    this.resetSteps();
    this.logs = [
      `connect-test ${targetHost}:${portNumber}`,
      `flow: default-network -> dns -> tcp -> http`,
      `tcp-timeout: ${this.tcpTimeoutMs}ms`,
      `http-timeout: ${this.httpTimeoutMs}ms`
    ];
    try {
      const networkStartedAt = Date.now();
      this.updateStep(0, '检测中', '--', '--', '正在读取系统默认网络', '--');
      const hasNet = await NetworkInfoService.hasDefaultNet();
      const networkDurationMs = Date.now() - networkStartedAt;
      if (!hasNet) {
        this.updateStep(0, '失败', `${networkDurationMs}ms`, '系统未确认可用默认网络', ToolLimitMessages.EMULATOR_LIMITED_ACTION, 'hasDefaultNet=false');
        this.skipSteps(1, '默认网络失败，未继续 DNS/TCP/HTTP');
        this.finishWithFailure('默认网络');
        return;
      }
      this.updateStep(0, '成功', `${networkDurationMs}ms`, '--', '继续 DNS 解析', 'hasDefaultNet=true');
      this.appendLogForStep(0);

      this.updateStep(1, '检测中', '--', '--', '正在解析目标地址', '--');
      if (this.isLiteralAddress(targetHost)) {
        this.updateStep(1, '跳过', '0ms', '目标是 IP 地址，无需域名解析', '继续 TCP 连接', targetHost);
      } else {
        const dns = await DnsService.resolveHost(targetHost, '全部');
        if (!dns.success) {
          this.updateStep(1, '失败', `${dns.durationMs}ms`, this.getDnsFailureReason(dns.errorMessage), ToolLimitMessages.DNS_FAILURE_ACTION, `host=${dns.host}`);
          this.appendLogForStep(1);
          this.skipSteps(2, 'DNS 失败，未继续 TCP/HTTP');
          this.finishWithFailure('DNS');
          return;
        }
        this.updateStep(1, '成功', `${dns.durationMs}ms`, '--', '继续 TCP 连接', this.formatDnsRecords(dns.records));
      }
      this.appendLogForStep(1);

      this.updateStep(2, '检测中', '--', '--', '正在建立 TCP 连接', '--');
      const tcp = await TcpProbeService.probe(targetHost, portNumber, this.tcpTimeoutMs);
      if (tcp.status !== 'open') {
        this.updateStep(2, '失败', `${tcp.durationMs}ms`, this.getTcpFailureReason(tcp.errorMessage), ToolLimitMessages.TCP_UNREACHABLE_ACTION, this.formatTcpDetail(tcp.resolvedAddress, tcp.status));
        this.appendLogForStep(2);
        this.skipSteps(3, 'TCP 失败，未继续 HTTP');
        this.finishWithFailure('TCP');
        return;
      }
      this.updateStep(2, '成功', `${tcp.durationMs}ms`, '--', '继续 HTTP 请求', this.formatTcpDetail(tcp.resolvedAddress, tcp.status));
      this.appendLogForStep(2);

      this.updateStep(3, '检测中', '--', '--', '正在发送 HTTP GET', '--');
      const httpTarget = this.buildHttpTarget(targetHost, portNumber);
      const http = await HttpProbeService.request(httpTarget, this.httpTimeoutMs);
      if (!http.success) {
        this.updateStep(3, '失败', `${http.durationMs}ms`, this.getHttpFailureReason(http.statusCode, http.errorMessage), ToolLimitMessages.HTTP_FAILURE_ACTION, this.formatHttpDetail(http.url, http.statusCode));
        this.appendLogForStep(3);
        this.finishWithFailure('HTTP');
        return;
      }
      this.updateStep(3, '成功', `${http.durationMs}ms`, '--', '默认网络、DNS、TCP 与 HTTP 均返回真实可用结果', this.formatHttpDetail(http.url, http.statusCode));
      this.appendLogForStep(3);
      this.summary = '四步均通过';
      this.failureLayer = '--';
      this.logs = this.logs.concat(['summary: 默认网络、DNS、TCP、HTTP 均返回成功结果']);
    } catch (error) {
      this.summary = '测试异常';
      this.failureLayer = '异常';
      this.logs = this.logs.concat([`error: ${this.formatError(error)}`, ToolLimitMessages.EMULATOR_LIMITED_ACTION]);
    } finally {
      this.running = false;
    }
  }

  build() {
    Column() {
      ToolPageShell({ title: '连接测试', subtitle: '默认网络、DNS、TCP、HTTP 分层定位', accentColor: '#20D6C5' }) {
        WarningNotice({
          title: '能力边界',
          message: '连接测试按默认网络、DNS、TCP、HTTP 四步顺序执行；后续层失败不会覆盖前置层真实结果。' + ToolLimitMessages.HTTP + ToolLimitMessages.HTTP_FALLBACK,
          accentColor: '#20D6C5'
        })
        TargetInputCard({ title: '目标与端口', placeholder: '主机或 IP', target: $target, showPort: true, port: $port })
        QuickChipRow({ items: this.quickTargets, accentColor: '#20D6C5', onSelect: (value: string) => {
          this.target = value;
        } })
        QuickChipRow({ items: this.quickPorts, accentColor: '#20D6C5', onSelect: (value: string) => {
          this.port = value;
        } })
        this.ActionButton('开始测试')
        ResultStatGrid({ items: this.buildStats() })
        this.StepTimeline()
        TerminalPanel({ title: this.running ? '测试中' : '测试结果', command: `connect-test ${this.target}:${this.port}`, logs: this.logs, accentColor: '#20D6C5' })
      }
    }
    .width('100%')
    .height('100%')
  }

  buildStats(): Array<ResultStatItem> {
    return [
      new ResultStatItem('失败层', this.failureLayer, this.failureLayer === '--' ? AppColors.green : AppColors.orange),
      new ResultStatItem('总结', this.summary, '#20D6C5'),
      new ResultStatItem('TCP', this.steps[2].status, AppColors.orange),
      new ResultStatItem('HTTP', this.steps[3].status, '#20D6C5')
    ];
  }

  resetSteps(): void {
    this.steps = [
      new ConnectionStepState('默认网络', '网络入口', AppColors.blue, '确认系统默认网络可用后继续 DNS 解析'),
      new ConnectionStepState('DNS', '域名解析', AppColors.green, '解析目标地址后继续 TCP 连接'),
      new ConnectionStepState('TCP', '端口连通', AppColors.orange, '端口可达后继续 HTTP 请求'),
      new ConnectionStepState('HTTP', '应用请求', '#20D6C5', '验证目标站点真实 HTTP 响应')
    ];
  }

  updateStep(index: number, status: string, durationText: string, reason: string, advice: string, detail: string): void {
    const next = this.steps.slice();
    next[index].status = status;
    next[index].durationText = durationText;
    next[index].reason = reason;
    next[index].advice = advice;
    next[index].detail = detail;
    this.steps = next;
  }

  skipSteps(startIndex: number, reason: string): void {
    const next = this.steps.slice();
    for (let index = startIndex; index < next.length; index++) {
      next[index].status = '跳过';
      next[index].durationText = '--';
      next[index].reason = reason;
      next[index].advice = '先处理前置失败层，再重新测试';
      next[index].detail = '--';
    }
    this.steps = next;
  }

  finishWithFailure(layer: string): void {
    this.failureLayer = layer;
    this.summary = `${layer} 层失败`;
    this.logs = this.logs.concat([`summary: ${layer} 层失败，后续层不覆盖前置真实结果`]);
  }

  appendLogForStep(index: number): void {
    const step = this.steps[index];
    this.logs = this.logs.concat([
      `${step.label}: status=${step.status} duration=${step.durationText}`,
      `detail: ${step.detail}`,
      `reason: ${step.reason}`,
      `advice: ${step.advice}`
    ]);
  }

  getValidatedPort(): number {
    const portText = this.port.trim();
    if (portText.length === 0) {
      return 0;
    }
    for (let index = 0; index < portText.length; index++) {
      const code = portText.charCodeAt(index);
      if (code < 48 || code > 57) {
        return 0;
      }
    }
    const portNumber = Number(portText);
    if (portNumber < 1 || portNumber > 65535) {
      return 0;
    }
    return portNumber;
  }

  isLiteralAddress(target: string): boolean {
    const host = this.extractHost(target);
    if (host.indexOf(':') >= 0) {
      return true;
    }
    const parts = host.split('.');
    if (parts.length !== 4) {
      return false;
    }
    for (let index = 0; index < parts.length; index++) {
      const value = Number(parts[index]);
      if (!Number.isInteger(value) || value < 0 || value > 255) {
        return false;
      }
    }
    return true;
  }

  extractHost(target: string): string {
    let host = target.trim();
    const schemeIndex = host.indexOf('://');
    if (schemeIndex >= 0) {
      host = host.substring(schemeIndex + 3);
    }
    const slashIndex = host.indexOf('/');
    if (slashIndex >= 0) {
      host = host.substring(0, slashIndex);
    }
    const queryIndex = host.indexOf('?');
    if (queryIndex >= 0) {
      host = host.substring(0, queryIndex);
    }
    if (host.startsWith('[')) {
      const bracketEnd = host.indexOf(']');
      if (bracketEnd > 0) {
        return host.substring(1, bracketEnd);
      }
    }
    const colonIndex = host.indexOf(':');
    if (colonIndex > 0 && host.indexOf(':', colonIndex + 1) < 0) {
      host = host.substring(0, colonIndex);
    }
    return host;
  }

  buildHttpTarget(target: string, portNumber: number): string {
    if (target.startsWith('http://') || target.startsWith('https://')) {
      return target;
    }
    const host = this.formatHostForUrl(this.extractHost(target));
    if (portNumber === 443) {
      return `https://${host}`;
    }
    if (portNumber === 80) {
      return `http://${host}`;
    }
    return `http://${host}:${portNumber}`;
  }

  formatHostForUrl(host: string): string {
    if (host.indexOf(':') >= 0 && !host.startsWith('[')) {
      return `[${host}]`;
    }
    return host;
  }

  formatDnsRecords(records: Array<DnsRecord>): string {
    const values: Array<string> = [];
    records.forEach((record: DnsRecord) => {
      const type = record.type.length > 0 ? record.type : 'IP';
      const value = record.value.length > 0 ? record.value : '--';
      values.push(`${type}:${value}`);
    });
    return values.length > 0 ? values.join(', ') : '--';
  }

  formatTcpDetail(address: string, status: string): string {
    const resolvedAddress = address.length > 0 ? address : '--';
    return `address=${resolvedAddress} status=${status}`;
  }

  formatHttpDetail(url: string, statusCode: number): string {
    const statusText = statusCode > 0 ? `${statusCode}` : '--';
    return `url=${url} status=${statusText}`;
  }

  getDnsFailureReason(errorMessage: string): string {
    return errorMessage.length > 0 ? errorMessage : '系统解析未返回可用记录';
  }

  getTcpFailureReason(errorMessage: string): string {
    return errorMessage.length > 0 ? errorMessage : 'TCP 连接未建立，可能为端口关闭、网络不可达或超时';
  }

  getHttpFailureReason(statusCode: number, errorMessage: string): string {
    if (errorMessage.length > 0) {
      return errorMessage;
    }
    if (statusCode > 0) {
      return `HTTP 状态码 ${statusCode} 不在 2xx-3xx 范围`;
    }
    return 'HTTP 请求未返回成功响应';
  }

  getStatusColor(status: string, fallbackColor: string): string {
    if (status === '成功') {
      return AppColors.green;
    }
    if (status === '失败') {
      return AppColors.orange;
    }
    if (status === '检测中') {
      return fallbackColor;
    }
    if (status === '跳过') {
      return AppColors.disabledText;
    }
    return '#A7ABB4';
  }

  formatError(error: Object): string {
    if (error instanceof Error && error.message.length > 0) {
      return error.message;
    }
    return '系统未返回更具体异常信息';
  }

  @Builder
  StepTimeline() {
    Column({ space: 10 }) {
      ForEach(this.steps, (step: ConnectionStepState, index: number) => {
        Row({ space: 10 }) {
          Text(`${index + 1}`)
            .fontSize(13)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
            .width(28)
            .height(28)
            .textAlign(TextAlign.Center)
            .backgroundColor(this.getStatusColor(step.status, step.color))
            .borderRadius(14)
          Column({ space: 7 }) {
            Row() {
              Column({ space: 2 }) {
                Text(step.label)
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#FFFFFF')
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Text(step.layer)
                  .fontSize(11)
                  .fontColor('#A7ABB4')
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .layoutWeight(1)
              Text(step.status)
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.getStatusColor(step.status, step.color))
                .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                .backgroundColor('#202226')
                .border({ width: 1, color: '#363940' })
                .borderRadius(10)
            }
            .width('100%')
            Text(`耗时：${step.durationText}`)
              .fontSize(12)
              .fontColor('#D1D5DB')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(`失败原因：${step.reason}`)
              .fontSize(12)
              .fontColor('#D1D5DB')
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(`下一步建议：${step.advice}`)
              .fontSize(12)
              .fontColor('#A7ABB4')
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .layoutWeight(1)
        }
        .width('100%')
        .padding(12)
        .backgroundColor('#25272C')
        .border({ width: 1, color: '#363940' })
        .borderRadius(12)
      }, (step: ConnectionStepState, index: number) => `${index}-${step.label}`)
    }
    .width('100%')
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
      .borderRadius(12)
      .onClick(() => {
        this.run();
      })
  }
}
