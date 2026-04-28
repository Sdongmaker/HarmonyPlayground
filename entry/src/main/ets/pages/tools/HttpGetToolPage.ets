import { AppColors } from '../../theme/AppTheme';
import { HttpProbeService } from '../../services/HttpProbeService';
import { HttpHeaderItem, HttpProbeResult } from '../../models/NetworkToolModels';
import { ToolPageShell } from '../../components/tools/ToolPageShell';
import { TargetInputCard } from '../../components/tools/TargetInputCard';
import { QuickChipRow } from '../../components/tools/QuickChipRow';
import { ResultStatGrid, ResultStatItem } from '../../components/tools/ResultStatGrid';
import { TerminalPanel } from '../../components/tools/TerminalPanel';
import { WarningNotice } from '../../components/tools/WarningNotice';
import { ToolLimitMessages } from '../../utils/ToolLimitMessages';

@Entry
@Component
struct HttpGetToolPage {
  @State target: string = 'https://www.huawei.com';
  @State unusedPort: string = '';
  @State running: boolean = false;
  @State status: string = '等待请求';
  @State statusCode: number = 0;
  @State duration: number = 0;
  @State headerCount: number = 0;
  @State bodySize: number = 0;
  @State logs: Array<string> = ['输入 URL 后点击请求'];
  private quickTargets: Array<string> = ['https://www.huawei.com', 'https://developer.huawei.com', 'https://www.baidu.com'];

  async run(): Promise<void> {
    if (this.running) {
      return;
    }
    this.running = true;
    this.status = '请求中';
    this.statusCode = 0;
    this.duration = 0;
    this.headerCount = 0;
    this.bodySize = 0;
    this.logs = [`request: GET ${this.target}`, 'result: pending'];
    try {
      const result = await HttpProbeService.request(this.target, 10000);
      this.status = result.success ? '完成' : '失败';
      this.statusCode = result.statusCode;
      this.duration = result.durationMs;
      this.headerCount = result.headers.length;
      this.bodySize = result.bodySize;
      this.logs = this.buildResultLogs(result);
    } catch (error) {
      this.status = '失败';
      this.logs = [
        `request: GET ${this.target}`,
        'result: failed',
        'status: --',
        'duration: --',
        'headers: 0',
        'body bytes: 0 B',
        '',
        'failure reason: HTTP 请求失败，请检查 URL、DNS、TCP 或证书状态。',
        `next: ${ToolLimitMessages.HTTP_FAILURE_ACTION}`
      ];
    } finally {
      this.running = false;
    }
  }

  build() {
    Column() {
      ToolPageShell({ title: 'HTTP GET', subtitle: '请求状态码、响应头和耗时', accentColor: '#20BFC6' }) {
        WarningNotice({ title: '能力边界', message: ToolLimitMessages.HTTP + ToolLimitMessages.HTTP_FALLBACK, accentColor: '#20BFC6' })
        TargetInputCard({ title: 'URL', placeholder: '例如 https://www.huawei.com', target: $target, showPort: false, port: $unusedPort })
        QuickChipRow({ items: this.quickTargets, accentColor: '#20BFC6', onSelect: (value: string) => {
          this.target = value;
        } })
        this.ActionButton('发送 GET')
        ResultStatGrid({ items: this.buildStats() })
        TerminalPanel({ title: this.status, command: `curl -i ${this.target}`, logs: this.logs, accentColor: '#20BFC6' })
      }
    }
    .width('100%')
    .height('100%')
  }

  buildStats(): Array<ResultStatItem> {
    return [
      new ResultStatItem('结果', this.status, this.getRunStatusColor()),
      new ResultStatItem('Status', this.formatStatusCode(this.statusCode), AppColors.blue),
      new ResultStatItem('Duration', this.formatDuration(this.duration), '#20BFC6'),
      new ResultStatItem('Headers', this.headerCount.toString(), AppColors.green),
      new ResultStatItem('Body Bytes', this.formatBytes(this.bodySize), AppColors.green)
    ];
  }

  private buildResultLogs(result: HttpProbeResult): Array<string> {
    const lines: Array<string> = [
      `request: ${result.method} ${result.url}`,
      `result: ${result.success ? 'success' : 'failed'}`,
      `status: ${this.formatStatusCode(result.statusCode)}`,
      `duration: ${this.formatDuration(result.durationMs)}`,
      `headers: ${result.headers.length}`,
      `body bytes: ${this.formatBytes(result.bodySize)}`
    ];

    if (!result.success) {
      lines.push('');
      lines.push(`failure reason: ${this.getFailureReason(result)}`);
      lines.push(`next: ${ToolLimitMessages.HTTP_FAILURE_ACTION}`);
    }

    lines.push('');
    lines.push('response headers:');
    if (result.headers.length === 0) {
      lines.push('(none returned)');
    } else {
      result.headers.forEach((header: HttpHeaderItem) => {
        lines.push(`${header.key}: ${header.value}`);
      });
    }

    lines.push('');
    lines.push('body preview:');
    if (result.bodyPreview.length > 0) {
      lines.push(result.bodyPreview);
    } else {
      lines.push('(empty or unavailable)');
    }

    return lines;
  }

  private getFailureReason(result: HttpProbeResult): string {
    if (result.errorMessage.length > 0) {
      return result.errorMessage;
    }
    if (result.statusCode > 0) {
      return `HTTP 状态码 ${result.statusCode} 不在 2xx/3xx 成功范围。`;
    }
    return '未收到有效 HTTP 响应。';
  }

  private getRunStatusColor(): string {
    if (this.status === '完成') {
      return AppColors.green;
    }
    if (this.status === '失败') {
      return AppColors.orange;
    }
    return '#20BFC6';
  }

  private formatStatusCode(statusCode: number): string {
    if (statusCode <= 0) {
      return '--';
    }
    return statusCode.toString();
  }

  private formatDuration(durationMs: number): string {
    if (durationMs <= 0) {
      return '--';
    }
    return `${durationMs} ms`;
  }

  private formatBytes(bytes: number): string {
    const safeBytes = Math.max(0, Math.floor(bytes));
    if (safeBytes < 1024) {
      return `${safeBytes} B`;
    }
    if (safeBytes < 1024 * 1024) {
      return `${Math.round(safeBytes / 102.4) / 10} KB`;
    }
    return `${Math.round(safeBytes / 1024 / 102.4) / 10} MB`;
  }

  @Builder
  ActionButton(label: string) {
    Text(this.running ? '请求中...' : label)
      .fontSize(16)
      .fontWeight(FontWeight.Bold)
      .fontColor('#FFFFFF')
      .width('100%')
      .height(48)
      .textAlign(TextAlign.Center)
      .backgroundColor(this.running ? AppColors.disabledText : '#20BFC6')
      .borderRadius(12)
      .onClick(() => {
        this.run();
      })
  }
}
