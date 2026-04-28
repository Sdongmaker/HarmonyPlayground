import { AppColors } from '../../theme/AppTheme';
import { LanDeviceResult } from '../../models/NetworkToolModels';
import { LanCandidateResult, LanScanService, ScanProgress } from '../../services/LanScanService';
import { ToolPageShell } from '../../components/tools/ToolPageShell';
import { ProgressPanel } from '../../components/tools/ProgressPanel';
import { TerminalPanel } from '../../components/tools/TerminalPanel';
import { WarningNotice } from '../../components/tools/WarningNotice';
import { ToolLimitMessages } from '../../utils/ToolLimitMessages';

@Entry
@Component
struct LanScanToolPage {
  @State running: boolean = false;
  @State cancelled: boolean = false;
  @State progress: number = 0;
  @State scanned: number = 0;
  @State total: number = 0;
  @State currentHost: string = '';
  @State logs: Array<string> = ['点击开始后，从系统返回的本机私有 IPv4/网关生成同前缀候选地址'];

  async run(): Promise<void> {
    if (this.running) {
      this.cancelled = true;
      return;
    }
    this.running = true;
    this.cancelled = false;
    this.progress = 0;
    this.scanned = 0;
    this.total = 0;
    this.currentHost = '';
    this.logs = ['正在生成局域网候选地址...'];
    try {
      const candidateResult: LanCandidateResult = await LanScanService.getLanCandidateResult(false);
      const hosts = candidateResult.candidates;
      this.total = hosts.length;
      if (hosts.length === 0) {
        this.logs = [
          candidateResult.reason.length > 0 ? candidateResult.reason : '系统未返回/受限：未生成局域网候选地址。',
          ToolLimitMessages.SCAN_EMPTY_ACTION
        ];
        return;
      }
      const devices = await LanScanService.scanHosts(hosts, [22, 80, 443, 445, 554, 8080], 700, () => this.cancelled, (progress: ScanProgress) => {
        this.scanned = progress.scanned;
        this.total = progress.total;
        this.progress = progress.progress;
        this.currentHost = progress.currentHost;
      });
      const lines: Array<string> = [`扫描完成：发现 ${devices.length} 个有开放端口特征的候选设备`];
      if (candidateResult.notice.length > 0) {
        lines.push(candidateResult.notice);
      }
      devices.forEach((device: LanDeviceResult) => {
        lines.push(`${device.ip} ports=${device.openPorts.map(item => item.port).join(',')} latency=${device.latencyMs}ms`);
      });
      if (devices.length === 0) {
        lines.push(ToolLimitMessages.SCAN_EMPTY_ACTION);
      }
      this.logs = lines;
    } catch (error) {
      this.logs = this.logs.concat(['局域网扫描失败，可能缺少 Wi-Fi/位置权限或模拟器局域网能力受限。', ToolLimitMessages.SCAN_EMPTY_ACTION]);
    } finally {
      this.running = false;
    }
  }

  build() {
    Column() {
      ToolPageShell({ title: '局域网扫描', subtitle: '发现同网段常见服务', accentColor: '#5C6BE8' }) {
        WarningNotice({ title: '能力边界', message: ToolLimitMessages.LAN_SCAN + ToolLimitMessages.VERIFY_ON_DEVICE, accentColor: '#5C6BE8' })
        this.ActionButton(this.running ? '停止扫描' : '开始扫描')
        ProgressPanel({ title: '扫描进度', progress: this.progress, current: this.currentHost, scanned: this.scanned, total: this.total, accentColor: '#5C6BE8' })
        TerminalPanel({ title: this.running ? '扫描中' : '扫描结果', command: 'lan-scan --common', logs: this.logs, accentColor: '#5C6BE8' })
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  ActionButton(label: string) {
    Text(label)
      .fontSize(16)
      .fontWeight(FontWeight.Bold)
      .fontColor('#FFFFFF')
      .width('100%')
      .height(48)
      .textAlign(TextAlign.Center)
      .backgroundColor(this.running ? AppColors.orange : '#5C6BE8')
      .borderRadius(12)
      .onClick(() => {
        this.run();
      })
  }
}
