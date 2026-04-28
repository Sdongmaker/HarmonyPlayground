import { AppColors } from '../../theme/AppTheme';
import { TcpProbeService } from '../../services/TcpProbeService';
import { UdpProbeService } from '../../services/UdpProbeService';
import { TcpProbeResult, UdpProbeResult } from '../../models/NetworkToolModels';
import { ToolPageShell } from '../../components/tools/ToolPageShell';
import { TargetInputCard } from '../../components/tools/TargetInputCard';
import { QuickChipRow } from '../../components/tools/QuickChipRow';
import { TerminalPanel } from '../../components/tools/TerminalPanel';
import { WarningNotice } from '../../components/tools/WarningNotice';
import { ToolLimitMessages } from '../../utils/ToolLimitMessages';

@Entry
@Component
struct NetBiosToolPage {
  @State target: string = '192.168.1.1';
  @State port: string = '137';
  @State running: boolean = false;
  @State logs: Array<string> = [
    '主机名发现受系统 UDP/广播限制：当前不解析或猜测 NetBIOS 主机名、共享名、工作组或设备类型。',
    '证据口径：仅展示 UDP 137 发送状态与 TCP 139/445 真实连接结果。',
    '未发现证据时显示未发现 NetBIOS/SMB 可复核证据/能力受限。'
  ];
  private quickTargets: Array<string> = ['192.168.1.1', '192.168.0.1', '255.255.255.255'];
  private readonly smbPorts: Array<number> = [139, 445];

  async run(): Promise<void> {
    if (this.running) {
      return;
    }
    this.running = true;
    this.logs = [
      `netbios-smb-evidence ${this.target}`,
      '主机名发现：受 HarmonyOS 应用侧 UDP/广播能力限制，当前不返回或猜测 NetBIOS 主机名、工作组、共享或设备类型。',
      '证据采集：发送 UDP 137 探测，并逐项 TCP 连接 139/445。'
    ];
    try {
      const udp = await UdpProbeService.sendText(this.target, 137, 'NBSTAT');
      const tcpResults = await TcpProbeService.probePorts(this.target, this.smbPorts, 800);
      this.logs = this.logs.concat(this.buildEvidenceLines(udp, tcpResults));
    } catch (error) {
      this.logs = this.logs.concat([
        'NetBIOS/SMB 探测中断，请检查目标地址和网络权限。',
        '证据结论：未发现 NetBIOS/SMB 可复核证据，主机名发现能力受限。',
        ToolLimitMessages.UDP_LIMITED_ACTION
      ]);
    } finally {
      this.running = false;
    }
  }

  private buildEvidenceLines(udp: UdpProbeResult, tcpResults: Array<TcpProbeResult>): Array<string> {
    const lines: Array<string> = [];
    lines.push(this.formatUdpEvidence(udp));
    tcpResults.forEach((item: TcpProbeResult) => {
      lines.push(this.formatTcpEvidence(item));
    });
    lines.push(this.formatSummary(udp, tcpResults));
    lines.push(ToolLimitMessages.UDP_LIMITED_ACTION);
    return lines;
  }

  private formatUdpEvidence(udp: UdpProbeResult): string {
    const sentText = udp.sent ? '已发送' : '发送失败';
    return `UDP 137 NetBIOS Name Service: ${sentText} (${udp.status}, ${udp.durationMs}ms)；这是 UDP 发送状态，不代表收到响应或发现主机名。`;
  }

  private formatTcpEvidence(probe: TcpProbeResult): string {
    const statusText = probe.status === 'open' ? 'open' : 'closed/timeout';
    const resolvedText = probe.resolvedAddress.length > 0 && probe.resolvedAddress !== probe.host ? `, resolved=${probe.resolvedAddress}` : '';
    return `TCP ${probe.port} ${probe.serviceName}: ${statusText} (${probe.durationMs}ms${resolvedText})`;
  }

  private formatSummary(udp: UdpProbeResult, tcpResults: Array<TcpProbeResult>): string {
    const openPorts = tcpResults.filter((item: TcpProbeResult) => item.status === 'open').map((item: TcpProbeResult) => item.port.toString());
    if (openPorts.length > 0) {
      return `证据结论：发现 ${this.target} 的 TCP ${openPorts.join('/')} 可连接，可复核为 SMB/NetBIOS 暴露线索；未枚举共享、主机名或设备类型。`;
    }
    const udpPrefix = udp.sent ? 'UDP 137 已发送但未获得可解析响应；' : 'UDP 137 发送失败；';
    return `证据结论：${udpPrefix}TCP 139/445 未开放或超时，未发现 NetBIOS/SMB 可复核证据，主机名发现能力受限。`;
  }

  build() {
    Column() {
      ToolPageShell({ title: 'NetBIOS 扫描', subtitle: '主机名发现与 SMB 辅助判断', accentColor: '#6370EA' }) {
        WarningNotice({ title: '能力边界', message: ToolLimitMessages.NETBIOS + '主机名发现受系统 UDP/广播限制；本页不会补造 NetBIOS 主机名、共享名、工作组或设备类型，只展示 UDP 137 发送状态和 TCP 139/445 真实连接证据。' + ToolLimitMessages.VERIFY_ON_DEVICE, accentColor: '#6370EA' })
        TargetInputCard({ title: '目标地址', placeholder: 'IP 或广播地址', target: $target, showPort: false, port: $port })
        QuickChipRow({ items: this.quickTargets, accentColor: '#6370EA', onSelect: (value: string) => {
          this.target = value;
        } })
        this.ActionButton('开始扫描')
        TerminalPanel({ title: this.running ? '扫描中' : '扫描结果', command: `netbios-query ${this.target}`, logs: this.logs, accentColor: '#6370EA' })
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  ActionButton(label: string) {
    Text(this.running ? '扫描中...' : label)
      .fontSize(16)
      .fontWeight(FontWeight.Bold)
      .fontColor('#FFFFFF')
      .width('100%')
      .height(48)
      .textAlign(TextAlign.Center)
      .backgroundColor(this.running ? AppColors.disabledText : '#6370EA')
      .borderRadius(12)
      .onClick(() => {
        this.run();
      })
  }
}
