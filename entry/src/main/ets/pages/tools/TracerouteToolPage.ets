import { AppColors } from '../../theme/AppTheme';
import { DnsService } from '../../services/DnsService';
import { HttpProbeService } from '../../services/HttpProbeService';
import { TcpProbeService } from '../../services/TcpProbeService';
import { NetworkInfoService } from '../../services/NetworkInfoService';
import { DnsRecord } from '../../models/NetworkToolModels';
import { NetworkSnapshot } from '../../models/AppModels';
import { ToolPageShell } from '../../components/tools/ToolPageShell';
import { TargetInputCard } from '../../components/tools/TargetInputCard';
import { QuickChipRow } from '../../components/tools/QuickChipRow';
import { TerminalPanel } from '../../components/tools/TerminalPanel';
import { WarningNotice } from '../../components/tools/WarningNotice';
import { ToolLimitMessages } from '../../utils/ToolLimitMessages';

@Entry
@Component
struct TracerouteToolPage {
  @State target: string = 'www.huawei.com';
  @State port: string = '443';
  @State running: boolean = false;
  @State logs: Array<string> = ['当前为应用层路径分段诊断，不是内核 TTL traceroute；不会获取每跳路由。'];
  private quickTargets: Array<string> = ['www.huawei.com', 'www.baidu.com', 'developer.huawei.com'];
  private quickPorts: Array<string> = ['80', '443', '8080'];

  async run(): Promise<void> {
    if (this.running) {
      return;
    }
    this.running = true;
    const trimmedTarget = this.target.trim();
    if (trimmedTarget.length === 0) {
      this.logs = ['目标为空，请输入主机、IP 或 URL。'];
      this.running = false;
      return;
    }
    const portNumber = Number(this.port);
    if (!Number.isInteger(portNumber) || portNumber <= 0 || portNumber > 65535) {
      this.logs = ['端口无效，请输入 1-65535 范围内的端口。'];
      this.running = false;
      return;
    }
    this.logs = [
      `path-segment ${trimmedTarget}:${this.port}`,
      '说明：当前是应用层路径分段诊断，不是内核 TTL traceroute；不会修改 TTL，也不会获取每跳路由。',
      '说明：以下结果不是 hop 列表；只展示本机、默认网关、DNS、TCP、HTTP 等实际可取得的分段结果。',
      '中间路由跳点: -- | 未执行 TTL 递增探测，不生成或猜测中间跳点。'
    ];
    try {
      const snapshot = await NetworkInfoService.readNetworkSnapshot();
      this.logs = this.logs.concat(this.buildLocalSegmentLines(snapshot));

      const dns = await DnsService.resolveHost(trimmedTarget, 'A');
      const address = this.formatDnsRecords(dns.records);
      this.logs = this.logs.concat([
        `DNS 解析: ${dns.success ? '成功' : '失败'} | A ${address} | ${dns.durationMs}ms${dns.success ? '' : ` | ${this.reasonOrFallback(dns.errorMessage, '系统解析未返回匹配记录或能力受限')}`}`
      ]);

      const tcp = await TcpProbeService.probe(trimmedTarget, portNumber, 3000);
      const tcpAddress = this.valueOrDash(tcp.resolvedAddress);
      this.logs = this.logs.concat([
        `TCP 连接: ${tcp.status === 'open' ? '可达' : '不可达'} | ${tcpAddress}:${this.port} | ${tcp.durationMs}ms${tcp.status === 'open' ? '' : ` | ${this.reasonOrFallback(tcp.errorMessage, '连接失败、超时或被策略阻断')}`}`
      ]);

      if (tcp.status === 'open') {
        const http = await HttpProbeService.request(this.buildHttpTarget(trimmedTarget, portNumber), 5000);
        const statusCode = http.statusCode > 0 ? http.statusCode.toString() : '--';
        const httpState = http.statusCode > 0 ? '有响应' : '失败';
        const httpReason = http.statusCode > 0 ? (http.success ? 'HTTP 状态码表示请求成功' : 'HTTP 返回非 2xx/3xx，链路有响应但业务状态需确认') : this.reasonOrFallback(http.errorMessage, 'HTTP 请求失败或能力受限');
        this.logs = this.logs.concat([
          `HTTP 应用层: ${httpState} | ${this.valueOrDash(http.url)} | status ${statusCode} | ${http.durationMs}ms | ${httpReason}`
        ]);
      } else {
        this.logs = this.logs.concat([
          'HTTP 应用层: -- | TCP 分段不可达或受限，未发起 HTTP 请求，避免把不可达包装成 HTTP 结果。'
        ]);
      }

      this.logs = this.logs.concat([
        tcp.status === 'open' ? '诊断结果：本机/网关/DNS/TCP 已返回可用分段；HTTP 结果请以实际状态码判断应用层。' : '诊断结果：目标 TCP 端口不可达或超时；未发现真实中间跳点信息。',
        tcp.status === 'open' ? '' : ToolLimitMessages.TCP_UNREACHABLE_ACTION
      ].filter((item: string) => item.length > 0));
    } catch (error) {
      this.logs = this.logs.concat(['分段诊断失败，请检查网络状态。', ToolLimitMessages.EMULATOR_LIMITED_ACTION]);
    } finally {
      this.running = false;
    }
  }

  build() {
    Column() {
      ToolPageShell({ title: '路径分段诊断', subtitle: '非 TTL Traceroute', accentColor: '#9C27B0' }) {
        WarningNotice({ title: '能力边界', message: ToolLimitMessages.TRACEROUTE + ToolLimitMessages.HTTP_FALLBACK, accentColor: '#9C27B0' })
        TargetInputCard({ title: '目标与端口', placeholder: '主机或 IP', target: $target, showPort: true, port: $port })
        QuickChipRow({ items: this.quickTargets, accentColor: '#9C27B0', onSelect: (value: string) => {
          this.target = value;
        } })
        QuickChipRow({ items: this.quickPorts, accentColor: '#9C27B0', onSelect: (value: string) => {
          this.port = value;
        } })
        this.ActionButton('开始诊断')
        TerminalPanel({ title: this.running ? '诊断中' : '诊断结果', command: `path-segment ${this.target}:${this.port}`, logs: this.logs, accentColor: '#9C27B0' })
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

  buildLocalSegmentLines(snapshot: NetworkSnapshot): Array<string> {
    const dnsServers = this.formatDnsServers(snapshot);
    const lines: Array<string> = [
      `本机: IPv4 ${this.valueOrDash(snapshot.ip)} | IPv6 ${this.valueOrDash(snapshot.ipv6)} | 网络 ${this.valueOrDash(snapshot.networkType)} | 接口 ${this.valueOrDash(snapshot.interfaceName)}`,
      `默认网关: ${this.valueOrDash(snapshot.gateway)}${snapshot.gateway === '--' ? ' | 系统未返回默认路由网关或权限受限' : ''}`,
      `DNS 服务器: ${dnsServers}${dnsServers === '--' ? ' | 系统未返回 DNS 或权限受限' : ''}`
    ];
    if (snapshot.limitationMessage.length > 0) {
      lines.push(`本机信息受限: ${snapshot.limitationMessage}`);
    }
    return lines;
  }

  formatDnsServers(snapshot: NetworkSnapshot): string {
    if (snapshot.dnsList.length > 0) {
      return snapshot.dnsList.join(', ');
    }
    return this.valueOrDash(snapshot.dns);
  }

  formatDnsRecords(records: Array<DnsRecord>): string {
    if (records.length === 0) {
      return '--';
    }
    return records.map((record: DnsRecord) => record.value).join(', ');
  }

  buildHttpTarget(target: string, portNumber: number): string {
    if (target.startsWith('http://') || target.startsWith('https://')) {
      return target;
    }
    if (portNumber === 443) {
      return `https://${target}`;
    }
    if (portNumber === 80) {
      return `http://${target}`;
    }
    return `http://${target}:${portNumber}`;
  }

  valueOrDash(value: string): string {
    return value.length > 0 ? value : '--';
  }

  reasonOrFallback(reason: string, fallback: string): string {
    return reason.length > 0 ? reason : fallback;
  }
}
