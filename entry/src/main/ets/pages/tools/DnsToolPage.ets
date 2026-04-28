import { AppColors } from '../../theme/AppTheme';
import { DnsRecord } from '../../models/NetworkToolModels';
import { DnsService } from '../../services/DnsService';
import { ToolPageShell } from '../../components/tools/ToolPageShell';
import { TargetInputCard } from '../../components/tools/TargetInputCard';
import { QuickChipRow } from '../../components/tools/QuickChipRow';
import { TerminalPanel } from '../../components/tools/TerminalPanel';
import { WarningNotice } from '../../components/tools/WarningNotice';
import { ToolLimitMessages } from '../../utils/ToolLimitMessages';

@Entry
@Component
struct DnsToolPage {
  @State target: string = 'www.huawei.com';
  @State unusedPort: string = '';
  @State running: boolean = false;
  @State status: string = '等待查询';
  @State logs: Array<string> = ['输入域名后点击查询；A/AAAA 来自系统返回 IP，CNAME 未返回时显示能力受限'];
  private quickTargets: Array<string> = ['www.huawei.com', 'www.baidu.com', 'www.qq.com', 'developer.huawei.com'];

  async run(): Promise<void> {
    if (this.running) {
      return;
    }
    this.running = true;
    this.status = '查询中';
    this.logs = [`resolve-system ${this.target} A AAAA CNAME`, DnsService.SYSTEM_RESOLVER_LIMITATION];
    try {
      const result = await DnsService.resolveHost(this.target, '全部');
      this.status = result.success ? '完成' : '失败';
      const lines: Array<string> = [
        `host: ${result.host}`,
        `server: ${result.serverName}`,
        `serverAddress: ${result.serverAddress}`,
        `duration: ${result.durationMs}ms`,
        DnsService.SYSTEM_RESOLVER_LIMITATION,
        'type | value | duration | error',
        this.buildRecordLine('A', result.records, result.durationMs, result.errorMessage),
        this.buildRecordLine('AAAA', result.records, result.durationMs, result.errorMessage),
        this.buildCnameLimitLine()
      ];
      if (!result.success) {
        lines.push(ToolLimitMessages.DNS_FAILURE_ACTION);
      }
      this.logs = lines;
    } catch (error) {
      this.status = '失败';
      this.logs = ['DNS 查询失败，请检查域名和网络状态。', ToolLimitMessages.DNS_FAILURE_ACTION];
    } finally {
      this.running = false;
    }
  }

  build() {
    Column() {
      ToolPageShell({ title: 'DNS 查询', subtitle: '使用系统 DNS 解析主机地址', accentColor: '#2E8CA0' }) {
        WarningNotice({
          title: '能力边界',
          message: DnsService.SYSTEM_RESOLVER_LIMITATION + ToolLimitMessages.DNS + ToolLimitMessages.HTTP_FALLBACK,
          accentColor: '#2E8CA0'
        })
        TargetInputCard({ title: '域名', placeholder: '例如 www.huawei.com', target: $target, showPort: false, port: $unusedPort })
        QuickChipRow({ items: this.quickTargets, accentColor: '#2E8CA0', onSelect: (value: string) => {
          this.target = value;
        } })
        this.ActionButton('查询')
        TerminalPanel({ title: this.status, command: `resolve-system ${this.target} A AAAA CNAME`, logs: this.logs, accentColor: '#2E8CA0' })
      }
    }
    .width('100%')
    .height('100%')
  }

  buildRecordLine(recordType: string, records: Array<DnsRecord>, durationMs: number, resultError: string): string {
    const values: Array<string> = [];
    records.forEach((record: DnsRecord) => {
      if (record.type === recordType && values.indexOf(record.value) < 0) {
        values.push(record.value);
      }
    });
    const valueText = values.length > 0 ? values.join(', ') : '系统未返回';
    let errorText = values.length > 0 ? '--' : '系统未返回该类型地址';
    if (records.length === 0 && resultError.length > 0) {
      errorText = resultError;
    }
    return `${recordType} | ${valueText} | ${durationMs}ms | ${errorText}`;
  }

  buildCnameLimitLine(): string {
    return `CNAME | 系统未返回/能力受限 | -- | ${DnsService.CNAME_UNAVAILABLE_MESSAGE}`;
  }

  @Builder
  ActionButton(label: string) {
    Text(this.running ? '查询中...' : label)
      .fontSize(16)
      .fontWeight(FontWeight.Bold)
      .fontColor('#FFFFFF')
      .width('100%')
      .height(48)
      .textAlign(TextAlign.Center)
      .backgroundColor(this.running ? AppColors.disabledText : '#2E8CA0')
      .borderRadius(12)
      .onClick(() => {
        this.run();
      })
  }
}
