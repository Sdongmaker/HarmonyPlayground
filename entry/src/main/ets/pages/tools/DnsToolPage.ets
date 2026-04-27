import { AppColors } from '../../theme/AppTheme';
import { DnsRecord } from '../../models/NetworkToolModels';
import { DnsService } from '../../services/DnsService';
import { ToolPageShell } from '../../components/tools/ToolPageShell';
import { TargetInputCard } from '../../components/tools/TargetInputCard';
import { QuickChipRow } from '../../components/tools/QuickChipRow';
import { TerminalPanel } from '../../components/tools/TerminalPanel';
import { WarningNotice } from '../../components/tools/WarningNotice';

@Entry
@Component
struct DnsToolPage {
  @State target: string = 'www.huawei.com';
  @State unusedPort: string = '';
  @State running: boolean = false;
  @State status: string = '等待查询';
  @State logs: Array<string> = ['输入域名后点击查询'];
  private quickTargets: Array<string> = ['www.huawei.com', 'www.baidu.com', 'www.qq.com', 'developer.huawei.com'];

  async run(): Promise<void> {
    if (this.running) {
      return;
    }
    this.running = true;
    this.status = '查询中';
    this.logs = [`dig ${this.target} A`];
    try {
      const result = await DnsService.resolveHost(this.target, 'A');
      this.status = result.success ? '完成' : '失败';
      const lines: Array<string> = [`server: ${result.serverName}`, `duration: ${result.durationMs}ms`];
      if (result.records.length === 0) {
        lines.push(result.errorMessage.length > 0 ? result.errorMessage : '无解析记录');
        lines.push('建议：先确认 HTTP GET 是否可访问，再排查 DNS、证书或模拟器网络策略。');
      } else {
        result.records.forEach((record: DnsRecord) => {
          lines.push(`${record.value} ${record.type} ttl=${record.ttl}`);
        });
      }
      this.logs = lines;
    } catch (error) {
      this.status = '失败';
      this.logs = ['DNS 查询失败，请检查域名和网络状态。', '模拟器可能受 DNS、代理或默认网络能力限制；请先验证 HTTP GET，再在真机网络下复测。'];
    } finally {
      this.running = false;
    }
  }

  build() {
    Column() {
      ToolPageShell({ title: 'DNS 查询', subtitle: '使用系统 DNS 解析主机地址', accentColor: '#2E8CA0' }) {
        WarningNotice({
          title: '能力限制',
          message: '当前使用系统 DNS API，TTL、CNAME 和自定义 DNS 服务器字段可能无法完整获取。模拟器 DNS/代理策略可能影响结果，请结合 HTTP GET 验证。',
          accentColor: '#2E8CA0'
        })
        TargetInputCard({ title: '域名', placeholder: '例如 www.huawei.com', target: $target, showPort: false, port: $unusedPort })
        QuickChipRow({ items: this.quickTargets, accentColor: '#2E8CA0', onSelect: (value: string) => {
          this.target = value;
        } })
        this.ActionButton('查询')
        TerminalPanel({ title: this.status, command: `dig ${this.target} A`, logs: this.logs, accentColor: '#2E8CA0' })
      }
    }
    .width('100%')
    .height('100%')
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
