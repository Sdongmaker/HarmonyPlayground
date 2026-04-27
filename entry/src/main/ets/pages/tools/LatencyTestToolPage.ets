import { AppColors } from '../../theme/AppTheme';
import { HttpProbeService } from '../../services/HttpProbeService';
import { ToolPageShell } from '../../components/tools/ToolPageShell';
import { ProgressPanel } from '../../components/tools/ProgressPanel';
import { ResultStatGrid, ResultStatItem } from '../../components/tools/ResultStatGrid';
import { TerminalPanel } from '../../components/tools/TerminalPanel';

class LatencyProbeTarget {
  name: string = '';
  url: string = '';

  constructor(name: string, url: string) {
    this.name = name;
    this.url = url;
  }
}

@Entry
@Component
struct LatencyTestToolPage {
  @State running: boolean = false;
  @State progress: number = 0;
  @State avgMs: number = 0;
  @State successCount: number = 0;
  @State logs: Array<string> = ['批量测试常用目标 HTTP 延迟'];
  private targets: Array<LatencyProbeTarget> = [
    new LatencyProbeTarget('Huawei', 'https://www.huawei.com'),
    new LatencyProbeTarget('Baidu', 'https://www.baidu.com'),
    new LatencyProbeTarget('Developer', 'https://developer.huawei.com')
  ];

  async run(): Promise<void> {
    if (this.running) {
      return;
    }
    this.running = true;
    this.progress = 0;
    this.successCount = 0;
    let total = 0;
    this.logs = ['latency-test --http'];
    for (let index = 0; index < this.targets.length; index++) {
      const target = this.targets[index];
      const latency = await HttpProbeService.measureLatency(target.url, 3000);
      if (latency > 0) {
        this.successCount++;
        total += latency;
      }
      this.logs = this.logs.concat([`${target.name} ${latency > 0 ? latency + 'ms' : 'failed'}`]);
      this.progress = Math.round((index + 1) * 100 / this.targets.length);
    }
    this.avgMs = this.successCount > 0 ? Math.round(total / this.successCount) : 0;
    this.running = false;
  }

  build() {
    Column() {
      ToolPageShell({ title: '延迟测试', subtitle: '多目标 HTTP 响应延迟', accentColor: '#35B957' }) {
        this.ActionButton('开始测试')
        ProgressPanel({ title: '测试进度', progress: this.progress, current: this.running ? '正在测试目标' : '已完成', scanned: this.successCount, total: this.targets.length, accentColor: '#35B957' })
        ResultStatGrid({ items: this.buildStats() })
        TerminalPanel({ title: this.running ? '测试中' : '测试结果', command: 'latency-test --http', logs: this.logs, accentColor: '#35B957' })
      }
    }
    .width('100%')
    .height('100%')
  }

  buildStats(): Array<ResultStatItem> {
    return [
      new ResultStatItem('成功目标', this.successCount.toString(), AppColors.green),
      new ResultStatItem('平均延迟', `${this.avgMs}ms`, '#35B957'),
      new ResultStatItem('目标数', this.targets.length.toString(), AppColors.blue),
      new ResultStatItem('进度', `${this.progress}%`, AppColors.orange)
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
      .backgroundColor(this.running ? AppColors.disabledText : '#35B957')
      .borderRadius(24)
      .onClick(() => {
        this.run();
      })
  }
}
