import { AppColors } from '../../theme/AppTheme';
import { LanDeviceResult } from '../../models/NetworkToolModels';
import { LanScanService, ScanProgress } from '../../services/LanScanService';
import { ToolPageShell } from '../../components/tools/ToolPageShell';
import { ProgressPanel } from '../../components/tools/ProgressPanel';
import { TerminalPanel } from '../../components/tools/TerminalPanel';
import { WarningNotice } from '../../components/tools/WarningNotice';

@Entry
@Component
struct CameraDetectToolPage {
  @State running: boolean = false;
  @State cancelled: boolean = false;
  @State progress: number = 0;
  @State scanned: number = 0;
  @State total: number = 0;
  @State currentHost: string = '';
  @State logs: Array<string> = ['识别 RTSP/HTTP 等摄像头常见端口特征'];

  async run(): Promise<void> {
    if (this.running) {
      this.cancelled = true;
      return;
    }
    this.running = true;
    this.cancelled = false;
    try {
      const hosts = await LanScanService.getLanCandidates(false);
      this.total = hosts.length;
      const devices = await LanScanService.scanHosts(hosts, [554, 80, 443, 8000, 8080, 8899], 700, () => this.cancelled, (progress: ScanProgress) => {
        this.scanned = progress.scanned;
        this.total = progress.total;
        this.progress = progress.progress;
        this.currentHost = progress.currentHost;
      });
      const lines: Array<string> = [`检测完成：${devices.length} 个设备存在摄像头相关端口特征`];
      devices.forEach((device: LanDeviceResult) => {
        const ports = device.openPorts.map(item => item.port).join(',');
        const risk = ports.indexOf('554') >= 0 ? '中高' : '低/中';
        lines.push(`${device.ip} ports=${ports} risk=${risk}`);
      });
      if (devices.length === 0) {
        lines.push('未发现端口特征不代表不存在摄像设备；模拟器无法准确代表真实局域网，请真机同 Wi-Fi 验证。');
      }
      this.logs = lines;
    } catch (error) {
      this.logs = this.logs.concat(['摄像头检测失败，可能缺少 Wi-Fi/位置权限或模拟器局域网扫描能力受限。']);
    } finally {
      this.running = false;
    }
  }

  build() {
    Column() {
      ToolPageShell({ title: '摄像头检测', subtitle: '基于端口特征识别局域网摄像设备', accentColor: '#D93CEC' }) {
        WarningNotice({ title: '安全边界', message: '仅识别局域网资产端口特征，不进行弱口令测试、未授权访问或视频流读取。模拟器无法准确代表真实局域网，建议在真机同 Wi-Fi 环境验证。', accentColor: '#D93CEC' })
        this.ActionButton(this.running ? '停止检测' : '开始检测')
        ProgressPanel({ title: '检测进度', progress: this.progress, current: this.currentHost, scanned: this.scanned, total: this.total, accentColor: '#D93CEC' })
        TerminalPanel({ title: this.running ? '检测中' : '检测结果', command: 'camera-detect --lan', logs: this.logs, accentColor: '#D93CEC' })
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
      .backgroundColor(this.running ? AppColors.orange : '#D93CEC')
      .borderRadius(12)
      .onClick(() => {
        this.run();
      })
  }
}
