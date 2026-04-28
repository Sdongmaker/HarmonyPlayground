import { AppColors } from '../../theme/AppTheme';
import { getPortServiceHint, PortDefinition, TCP_PORT_GROUPS, TcpPortGroup } from '../../models/NetworkToolModels';
import { TcpProbeService } from '../../services/TcpProbeService';
import { ToolPageShell } from '../../components/tools/ToolPageShell';
import { TargetInputCard } from '../../components/tools/TargetInputCard';
import { QuickChipRow } from '../../components/tools/QuickChipRow';
import { ResultStatGrid, ResultStatItem } from '../../components/tools/ResultStatGrid';
import { TerminalPanel } from '../../components/tools/TerminalPanel';
import { WarningNotice } from '../../components/tools/WarningNotice';
import { ToolLimitMessages } from '../../utils/ToolLimitMessages';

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
  private portGroups: Array<TcpPortGroup> = TCP_PORT_GROUPS;
  private probeTimeoutMs: number = 3000;

  async run(): Promise<void> {
    if (this.running) {
      return;
    }
    const targetHost = this.target.trim();
    if (targetHost.length === 0) {
      this.status = '目标无效';
      this.duration = 0;
      this.resolvedAddress = '--';
      this.logs = ['请输入主机名或 IP 地址。'];
      return;
    }
    const portNumber = this.getValidatedPort();
    if (portNumber < 1) {
      this.status = '端口无效';
      this.duration = 0;
      this.resolvedAddress = '--';
      this.logs = [this.getPortValidationMessage()];
      return;
    }
    this.target = targetHost;
    this.port = `${portNumber}`;
    const serviceHint = getPortServiceHint(portNumber, 'TCP');
    this.running = true;
    this.status = '连接中';
    this.duration = 0;
    this.resolvedAddress = '解析中';
    this.logs = [
      `nc -vz ${targetHost} ${portNumber}`,
      `端口用途提示: ${serviceHint}`,
      `timeout: ${this.probeTimeoutMs}ms`,
      '说明：这是 TCP 连接探测，只判断指定端口 connect 是否成功。',
      '说明：服务提示只是端口用途提示，不代表真实服务识别。'
    ];
    const startedAt = Date.now();
    try {
      const result = await TcpProbeService.probe(targetHost, portNumber, this.probeTimeoutMs);
      this.status = result.status === 'open' ? '开放' : '关闭/超时';
      this.duration = result.durationMs;
      this.resolvedAddress = result.resolvedAddress.length > 0 ? result.resolvedAddress : '--';
      this.logs = [
        `host: ${result.host}`,
        `address: ${this.resolvedAddress}`,
        `port: ${result.port}`,
        `端口用途提示: ${getPortServiceHint(result.port, 'TCP')}`,
        `status: ${result.status}`,
        `duration: ${result.durationMs}ms`,
        result.status === 'open' ? 'result: TCP connect 建立成功' : `reason: ${this.getFailureReason(result.errorMessage)}`,
        result.status === 'open' ? '' : `advice: ${ToolLimitMessages.TCP_UNREACHABLE_ACTION}`
      ].filter((item: string) => item.length > 0);
    } catch (error) {
      this.status = '失败';
      this.duration = Date.now() - startedAt;
      this.resolvedAddress = '--';
      this.logs = [
        `host: ${targetHost}`,
        `port: ${portNumber}`,
        `端口用途提示: ${serviceHint}`,
        'status: failed',
        `duration: ${this.duration}ms`,
        `reason: ${this.formatError(error)}`,
        `advice: ${ToolLimitMessages.TCP_UNREACHABLE_ACTION}`
      ];
    } finally {
      this.running = false;
    }
  }

  build() {
    Column() {
      ToolPageShell({ title: 'TCP 连接测试', subtitle: '检测主机端口连通性', accentColor: '#F28C2B' }) {
        WarningNotice({ title: '能力边界', message: ToolLimitMessages.TCP + ToolLimitMessages.HTTP_FALLBACK, accentColor: '#F28C2B' })
        TargetInputCard({ title: '目标与自定义端口', placeholder: '主机或 IP', target: $target, showPort: true, port: $port })
        QuickChipRow({ items: this.quickTargets, accentColor: '#F28C2B', onSelect: (value: string) => {
          this.target = value;
        } })
        this.PortGroupSelector()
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
      new ResultStatItem('端口用途', this.getCurrentServiceHint(), AppColors.purple)
    ];
  }

  getValidatedPort(): number {
    const portText = this.port.trim();
    if (!this.isPortDigits(portText)) {
      return 0;
    }
    const portNumber = Number(portText);
    if (portNumber < 1 || portNumber > 65535) {
      return 0;
    }
    return portNumber;
  }

  getPortValidationMessage(): string {
    const portText = this.port.trim();
    if (portText.length === 0) {
      return '请输入 1-65535 范围内的端口。';
    }
    if (!this.isPortDigits(portText)) {
      return '端口必须是 1-65535 范围内的整数。';
    }
    return '端口必须在 1-65535 范围内。';
  }

  isPortDigits(portText: string): boolean {
    if (portText.length === 0) {
      return false;
    }
    for (let index = 0; index < portText.length; index++) {
      const code = portText.charCodeAt(index);
      if (code < 48 || code > 57) {
        return false;
      }
    }
    return true;
  }

  getCurrentServiceHint(): string {
    const portNumber = this.getValidatedPort();
    if (portNumber < 1) {
      return '待输入';
    }
    return getPortServiceHint(portNumber, 'TCP');
  }

  getFailureReason(errorMessage: string): string {
    const message = errorMessage.trim();
    if (message.length > 0) {
      return message;
    }
    return '连接未建立，可能为端口关闭、网络不可达或等待超时';
  }

  formatError(error: Object): string {
    if (error instanceof Error && error.message.length > 0) {
      return error.message;
    }
    return 'TCP 探测异常，系统未返回更具体错误';
  }

  @Builder
  PortGroupSelector() {
    Column({ space: 10 }) {
      Row() {
        Text('快捷端口')
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor('#F3F4F6')
          .layoutWeight(1)
        Text('TCP')
          .fontSize(10)
          .fontWeight(FontWeight.Bold)
          .fontColor('#8F949D')
      }
      .width('100%')

      Text('服务提示只是端口用途提示，不代表真实服务识别；开放/关闭只来自真实 TCP 连接结果。')
        .fontSize(12)
        .fontColor('#AEB4BD')
        .width('100%')

      ForEach(this.portGroups, (group: TcpPortGroup) => {
        Column({ space: 7 }) {
          Row({ space: 8 }) {
            Text(group.name)
              .fontSize(13)
              .fontWeight(FontWeight.Bold)
              .fontColor('#F7F8FA')
            Text(group.description)
              .fontSize(11)
              .fontColor('#8F949D')
              .layoutWeight(1)
          }
          .width('100%')

          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(group.ports, (item: PortDefinition) => {
              this.PortShortcutChip(item)
            }, (item: PortDefinition) => `${item.port}`)
          }
          .width('100%')
        }
        .width('100%')
      }, (group: TcpPortGroup) => group.name)
    }
    .width('100%')
    .padding(14)
    .backgroundColor('#25272C')
    .borderRadius(12)
    .border({ width: 1, color: '#363940' })
  }

  @Builder
  PortShortcutChip(item: PortDefinition) {
    Text(`${item.name} ${item.port}`)
      .fontSize(12)
      .fontWeight(FontWeight.Medium)
      .fontColor(this.port.trim() === `${item.port}` ? '#FFFFFF' : '#F28C2B')
      .padding({ left: 11, right: 11, top: 7, bottom: 7 })
      .backgroundColor(this.port.trim() === `${item.port}` ? '#F28C2B' : '#24262A')
      .borderRadius(13)
      .border({ width: 1, color: this.port.trim() === `${item.port}` ? '#F28C2B' : '#F28C2B33' })
      .margin({ right: 8, bottom: 8 })
      .onClick(() => {
        this.port = `${item.port}`;
      })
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
      .borderRadius(12)
      .onClick(() => {
        this.run();
      })
  }
}
