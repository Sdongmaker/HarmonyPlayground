import { AppColors } from '../../theme/AppTheme';
import { LanDeviceResult } from '../../models/NetworkToolModels';
import { LanScanService, ScanProgress } from '../../services/LanScanService';
import { ToolPageShell } from '../../components/tools/ToolPageShell';
import { ProgressPanel } from '../../components/tools/ProgressPanel';
import { TerminalPanel } from '../../components/tools/TerminalPanel';
import { WarningNotice } from '../../components/tools/WarningNotice';
import { ToolLimitMessages } from '../../utils/ToolLimitMessages';

class CameraPortEvidence {
  port: number = 0;
  label: string = '';
  riskLabel: string = '';

  constructor(port: number, label: string, riskLabel: string) {
    this.port = port;
    this.label = label;
    this.riskLabel = riskLabel;
  }
}

@Entry
@Component
struct CameraDetectToolPage {
  @State running: boolean = false;
  @State cancelled: boolean = false;
  @State progress: number = 0;
  @State scanned: number = 0;
  @State total: number = 0;
  @State currentHost: string = '';
  @State logs: Array<string> = ['仅基于 RTSP/HTTP/ONVIF 等开放端口记录摄像头风险证据'];
  private cameraPortEvidence: Array<CameraPortEvidence> = [
    new CameraPortEvidence(554, 'RTSP/554 视频流端口开放', '中高（RTSP 端口证据）'),
    new CameraPortEvidence(8899, 'ONVIF/8899 管理端口开放', '中高（ONVIF 端口证据）'),
    new CameraPortEvidence(8000, 'HTTP/8000 视频设备常见管理端口开放', '中（常见视频设备端口证据）'),
    new CameraPortEvidence(80, 'HTTP/80 Web 管理端口开放', '需复核（仅 HTTP 管理端口证据）'),
    new CameraPortEvidence(443, 'HTTPS/443 Web 管理端口开放', '需复核（仅 HTTPS 管理端口证据）'),
    new CameraPortEvidence(8080, 'HTTP/8080 Web 管理端口开放', '需复核（仅 HTTP 管理端口证据）')
  ];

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
      const devices = await LanScanService.scanHosts(hosts, this.getCameraProbePorts(), 700, () => this.cancelled, (progress: ScanProgress) => {
        this.scanned = progress.scanned;
        this.total = progress.total;
        this.progress = progress.progress;
        this.currentHost = progress.currentHost;
      });
      const lines: Array<string> = [`检测完成：发现 ${devices.length} 个候选地址存在摄像头相关端口证据`];
      devices.forEach((device: LanDeviceResult) => {
        const evidence = this.buildCameraPortEvidence(device);
        lines.push(`${device.ip} ports=${this.formatOpenPorts(device)} evidence=${evidence.join('；')} risk=${this.getCameraRiskLabel(device)}`);
      });
      if (devices.length === 0) {
        lines.push('未发现摄像头端口证据；不判断没有摄像头，可能是端口关闭、网段/VLAN 隔离、权限或模拟器扫描能力受限。');
        lines.push(ToolLimitMessages.SCAN_EMPTY_ACTION);
      }
      this.logs = lines;
    } catch (error) {
      this.logs = this.logs.concat(['摄像头检测失败，可能缺少 Wi-Fi/位置权限或模拟器局域网扫描能力受限。', ToolLimitMessages.SCAN_EMPTY_ACTION]);
    } finally {
      this.running = false;
    }
  }

  build() {
    Column() {
      ToolPageShell({ title: '摄像头检测', subtitle: '基于开放端口证据提示摄像头风险', accentColor: '#D93CEC' }) {
        WarningNotice({ title: '能力边界', message: ToolLimitMessages.CAMERA + ToolLimitMessages.VERIFY_ON_DEVICE, accentColor: '#D93CEC' })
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

  getCameraProbePorts(): Array<number> {
    const ports: Array<number> = [];
    this.cameraPortEvidence.forEach((item: CameraPortEvidence) => {
      ports.push(item.port);
    });
    return ports;
  }

  buildCameraPortEvidence(device: LanDeviceResult): Array<string> {
    const evidence: Array<string> = [];
    device.openPorts.forEach(item => {
      const label = this.getCameraPortEvidenceLabel(item.port);
      if (label.length > 0) {
        evidence.push(label);
      }
    });
    if (evidence.length === 0) {
      evidence.push('未发现摄像头端口证据');
    }
    return evidence;
  }

  getCameraRiskLabel(device: LanDeviceResult): string {
    let selected: string = '未发现证据';
    device.openPorts.forEach(item => {
      const evidence = this.findCameraPortEvidence(item.port);
      if (evidence.port === 554 || evidence.port === 8899) {
        selected = evidence.riskLabel;
      } else if (selected === '未发现证据' && evidence.riskLabel.length > 0) {
        selected = evidence.riskLabel;
      }
    });
    return selected;
  }

  getCameraPortEvidenceLabel(port: number): string {
    const evidence = this.findCameraPortEvidence(port);
    return evidence.label;
  }

  findCameraPortEvidence(port: number): CameraPortEvidence {
    for (let index = 0; index < this.cameraPortEvidence.length; index++) {
      if (this.cameraPortEvidence[index].port === port) {
        return this.cameraPortEvidence[index];
      }
    }
    return new CameraPortEvidence(0, '', '');
  }

  formatOpenPorts(device: LanDeviceResult): string {
    if (device.openPorts.length === 0) {
      return 'none';
    }
    return device.openPorts.map(item => item.port).join(',');
  }
}
