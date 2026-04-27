import { AppColors } from '../../theme/AppTheme';
import { HttpProbeService } from '../../services/HttpProbeService';
import { HttpHeaderItem } from '../../models/NetworkToolModels';
import { ToolPageShell } from '../../components/tools/ToolPageShell';
import { TargetInputCard } from '../../components/tools/TargetInputCard';
import { QuickChipRow } from '../../components/tools/QuickChipRow';
import { ResultStatGrid, ResultStatItem } from '../../components/tools/ResultStatGrid';
import { TerminalPanel } from '../../components/tools/TerminalPanel';
import { WarningNotice } from '../../components/tools/WarningNotice';

@Entry
@Component
struct HttpGetToolPage {
  @State target: string = 'https://www.huawei.com';
  @State unusedPort: string = '';
  @State running: boolean = false;
  @State status: string = '等待请求';
  @State statusCode: number = 0;
  @State duration: number = 0;
  @State bodySize: number = 0;
  @State logs: Array<string> = ['输入 URL 后点击请求'];
  private quickTargets: Array<string> = ['https://www.huawei.com', 'https://developer.huawei.com', 'https://www.baidu.com'];

  async run(): Promise<void> {
    if (this.running) {
      return;
    }
    this.running = true;
    this.status = '请求中';
    this.logs = [`curl -I ${this.target}`];
    try {
      const result = await HttpProbeService.request(this.target, 10000);
      this.status = result.success ? '完成' : '失败';
      this.statusCode = result.statusCode;
      this.duration = result.durationMs;
      this.bodySize = result.bodySize;
      const lines: Array<string> = [
        `${result.method} ${result.url}`,
        `status: ${result.statusCode}`,
        `duration: ${result.durationMs}ms`,
        `body: ${result.bodySize} chars`
      ];
      result.headers.forEach((header: HttpHeaderItem) => {
        lines.push(`${header.key}: ${header.value}`);
      });
      if (result.bodyPreview.length > 0) {
        lines.push('');
        lines.push(result.bodyPreview);
      }
      if (result.errorMessage.length > 0) {
        lines.push(result.errorMessage);
        lines.push('建议：若 DNS 成功但 HTTP 失败，请检查证书、代理、模拟器网络策略或目标站点访问限制。');
      }
      this.logs = lines;
    } catch (error) {
      this.status = '失败';
      this.logs = ['HTTP 请求失败，请检查 URL、DNS、TCP 或证书状态。', '模拟器网络、DNS、证书或代理策略可能影响 HTTPS；可切换 www.baidu.com 或真机复测。'];
    } finally {
      this.running = false;
    }
  }

  build() {
    Column() {
      ToolPageShell({ title: 'HTTP GET', subtitle: '请求状态码、响应头和耗时', accentColor: '#20BFC6' }) {
        WarningNotice({ title: 'Timing 说明', message: 'HarmonyOS HTTP API 不稳定提供 DNS/TCP/TLS/TTFB 分段耗时，当前展示总耗时。模拟器失败时请优先切换国内快捷目标或真机验证。', accentColor: '#20BFC6' })
        TargetInputCard({ title: 'URL', placeholder: '例如 https://www.huawei.com', target: $target, showPort: false, port: $unusedPort })
        QuickChipRow({ items: this.quickTargets, accentColor: '#20BFC6', onSelect: (value: string) => {
          this.target = value;
        } })
        this.ActionButton('发送 GET')
        ResultStatGrid({ items: this.buildStats() })
        TerminalPanel({ title: this.status, command: `curl ${this.target}`, logs: this.logs, accentColor: '#20BFC6' })
      }
    }
    .width('100%')
    .height('100%')
  }

  buildStats(): Array<ResultStatItem> {
    return [
      new ResultStatItem('状态码', this.statusCode.toString(), AppColors.blue),
      new ResultStatItem('耗时', `${this.duration}ms`, '#20BFC6'),
      new ResultStatItem('Body', `${this.bodySize}`, AppColors.green),
      new ResultStatItem('状态', this.status, this.status === '完成' ? AppColors.green : AppColors.orange)
    ];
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
