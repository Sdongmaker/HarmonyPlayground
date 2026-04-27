import { AppColors } from '../../theme/AppTheme';
import { LanDeviceResult } from '../../models/NetworkToolModels';
import { LanScanService, ScanProgress } from '../../services/LanScanService';
import { ToolPageShell } from '../../components/tools/ToolPageShell';
import { ProgressPanel } from '../../components/tools/ProgressPanel';
import { TerminalPanel } from '../../components/tools/TerminalPanel';
import { WarningNotice } from '../../components/tools/WarningNotice';

@Entry
@Component
struct LanScanToolPage {
  @State running: boolean = false;
  @State cancelled: boolean = false;
  @State progress: number = 0;
  @State scanned: number = 0;
  @State total: number = 0;
  @State currentHost: string = '';
  @State logs: Array<string> = ['点击开始后扫描局域网常见地址和常用端口'];

  async run(): Promise<void> {
    if (this.running) {
      this.cancelled = true;
      return;
    }
    this.running = true;
    this.cancelled = false;
    this.logs = ['正在生成局域网候选地址...'];
    try {
      const hosts = await LanScanService.getLanCandidates(false);
      this.total = hosts.length;
      const devices = await LanScanService.scanHosts(hosts, [22, 80, 443, 445, 554, 8080], 700, () => this.cancelled, (progress: ScanProgress) => {
        this.scanned = progress.scanned;
        this.total = progress.total;
        this.progress = progress.progress;
        this.currentHost = progress.currentHost;
      });
      const lines: Array<string> = [`扫描完成：发现 ${devices.length} 个有开放端口的设备`];
      devices.forEach((device: LanDeviceResult) => {
        lines.push(`${device.ip} ports=${device.openPorts.map(item => item.port).join(',')} latency=${device.latencyMs}ms`);
      });
      if (devices.length === 0) {
        lines.push('无开放端口不代表设备不存在；模拟器无法准确代表真实局域网，请真机同 Wi-Fi 验证。');
      }
      this.logs = lines;
    } catch (error) {
      this.logs = this.logs.concat(['局域网扫描失败，可能缺少 Wi-Fi/位置权限或模拟器局域网能力受限。']);
    } finally {
      this.running = false;
    }
  }

  build() {
    Column() {
      ToolPageShell({ title: '局域网扫描', subtitle: '发现同网段常见服务', accentColor: '#5C6BE8' }) {
        WarningNotice({ title: '扫描边界', message: '仅在用户点击后扫描当前局域网候选地址；无开放端口不代表设备不存在。模拟器无法准确代表真实局域网，建议在真机同 Wi-Fi 环境验证。', accentColor: '#5C6BE8' })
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
