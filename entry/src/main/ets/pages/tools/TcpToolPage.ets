import { AppColors } from '../../theme/AppTheme';
import { TcpProbeService } from '../../services/TcpProbeService';
import { ToolPageShell } from '../../components/tools/ToolPageShell';
import { TargetInputCard } from '../../components/tools/TargetInputCard';
import { QuickChipRow } from '../../components/tools/QuickChipRow';
import { ResultStatGrid, ResultStatItem } from '../../components/tools/ResultStatGrid';
import { TerminalPanel } from '../../components/tools/TerminalPanel';

@Entry
@Component
struct TcpToolPage {
  @State target: string = 'www.huawei.com';
  @State port: string = '443';
  @State running: boolean = false;
  @State status: string = '等待测试';
  @State duration: number = 0;
  @State resolvedAddress: string = '--';
  @State logs: Array<string> = ['输入主机和端口后点击测试'];
  private quickTargets: Array<string> = ['www.huawei.com', 'www.baidu.com', '192.168.1.1'];
  private quickPorts: Array<string> = ['22', '53', '80', '443', '554', '8080'];

  async run(): Promise<void> {
    if (this.running) {
      return;
    }
    const portNumber = Number(this.port);
    if (!Number.isInteger(portNumber) || portNumber <= 0 || portNumber > 65535) {
      this.status = '端口无效';
      this.logs = ['请输入 1-65535 范围内的端口。'];
      return;
    }
    this.running = true;
    this.status = '连接中';
    this.logs = [`nc -vz ${this.target} ${this.port}`];
    try {
      const result = await TcpProbeService.probe(this.target, portNumber, 3000);
      this.status = result.status === 'open' ? '开放' : '关闭/超时';
      this.duration = result.durationMs;
      this.resolvedAddress = result.resolvedAddress.length > 0 ? result.resolvedAddress : '--';
      this.logs = [
        `host: ${result.host}`,
        `address: ${this.resolvedAddress}`,
        `port: ${result.port} ${result.serviceName}`,
        `status: ${result.status}`,
        `duration: ${result.durationMs}ms`,
        result.errorMessage
      ].filter((item: string) => item.length > 0);
    } catch (error) {
      this.status = '失败';
      this.logs = ['TCP 测试失败，请检查目标、端口和网络权限。'];
    }
    this.running = false;
  }

  build() {
    Column() {
      ToolPageShell({ title: 'TCP 连接测试', subtitle: '检测主机端口连通性', accentColor: '#F28C2B' }) {
        TargetInputCard({ title: '目标与端口', placeholder: '主机或 IP', target: $target, showPort: true, port: $port })
        QuickChipRow({ items: this.quickTargets, accentColor: '#F28C2B', onSelect: (value: string) => {
          this.target = value;
        } })
        QuickChipRow({ items: this.quickPorts, accentColor: '#F28C2B', onSelect: (value: string) => {
          this.port = value;
        } })
        this.ActionButton('开始测试')
        ResultStatGrid({ items: this.buildStats() })
        TerminalPanel({ title: this.status, command: `nc -vz ${this.target} ${this.port}`, logs: this.logs, accentColor: '#F28C2B' })
      }
    }
    .width('100%')
    .height('100%')
  }

  buildStats(): Array<ResultStatItem> {
    return [
      new ResultStatItem('状态', this.status, this.status === '开放' ? AppColors.green : AppColors.orange),
      new ResultStatItem('耗时', `${this.duration}ms`, '#F28C2B'),
      new ResultStatItem('解析地址', this.resolvedAddress, AppColors.blue),
      new ResultStatItem('端口', this.port, AppColors.purple)
    ];
  }

  @Builder
  ActionButton(label: string) {
    Text(this.running ? '测试中...' : label)
      .fontSize(16)
      .fontWeight(FontWeight.Bold)
      .fontColor('#FFFFFF')
      .width('100%')
      .height(48)
      .textAlign(TextAlign.Center)
      .backgroundColor(this.running ? AppColors.disabledText : '#F28C2B')
      .borderRadius(24)
      .onClick(() => {
        this.run();
      })
  }
}
