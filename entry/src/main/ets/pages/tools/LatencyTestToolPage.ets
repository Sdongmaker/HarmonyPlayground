import { AppColors } from '../../theme/AppTheme';
import { LatencyTarget } from '../../models/NetworkToolModels';
import { HttpProbeService } from '../../services/HttpProbeService';
import { getLatencyTargets } from '../../services/LatencyTargetCatalog';
import { ToolPageShell } from '../../components/tools/ToolPageShell';
import { ProgressPanel } from '../../components/tools/ProgressPanel';
import { ResultStatGrid, ResultStatItem } from '../../components/tools/ResultStatGrid';
import { TerminalPanel } from '../../components/tools/TerminalPanel';
import { WarningNotice } from '../../components/tools/WarningNotice';
import { ToolLimitMessages } from '../../utils/ToolLimitMessages';

class LatencyDisplayItem {
  category: string = '';
  name: string = '';
  host: string = '';
  status: string = '等待';
  durationText: string = '--';

  constructor(target: LatencyTarget) {
    this.category = target.category;
    this.name = target.name;
    this.host = target.host;
  }
}

@Entry
@Component
struct LatencyTestToolPage {
  @State running: boolean = false;
  @State progress: number = 0;
  @State avgMs: number = 0;
  @State successCount: number = 0;
  @State logs: Array<string> = ['批量测试国内常用目标 HTTP 延迟'];
  @State displayItems: Array<LatencyDisplayItem> = [];
  private targets: Array<LatencyTarget> = getLatencyTargets();

  aboutToAppear() {
    this.displayItems = this.targets.map((target: LatencyTarget) => new LatencyDisplayItem(target));
  }

  async run(): Promise<void> {
    if (this.running) {
      return;
    }
    this.running = true;
    this.progress = 0;
    this.successCount = 0;
    this.displayItems = this.targets.map((target: LatencyTarget) => new LatencyDisplayItem(target));
    let total = 0;
    this.logs = ['latency-test --http'];
    for (let index = 0; index < this.targets.length; index++) {
      const target = this.targets[index];
      this.updateDisplayItem(index, '测试中', '...');
      const latency = await HttpProbeService.measureLatency(target.host, 3000);
      if (latency > 0) {
        this.successCount++;
        total += latency;
      }
      this.updateDisplayItem(index, latency > 0 ? '完成' : '失败', latency > 0 ? `${latency}ms` : 'failed');
      this.logs = this.logs.concat([`${target.category} / ${target.name} ${latency > 0 ? latency + 'ms' : 'failed'}`]);
      this.progress = Math.round((index + 1) * 100 / this.targets.length);
    }
    this.avgMs = this.successCount > 0 ? Math.round(total / this.successCount) : 0;
    if (this.successCount === 0) {
      this.logs = this.logs.concat(['全部目标失败，平均延迟保持 0。', ToolLimitMessages.SPEED_NODE_UNREACHABLE_ACTION]);
    }
    this.running = false;
  }

  build() {
    Column() {
      ToolPageShell({ title: '延迟测试', subtitle: '多目标 HTTP 响应延迟', accentColor: '#35B957' }) {
        WarningNotice({ title: '能力边界', message: ToolLimitMessages.LATENCY + ToolLimitMessages.HTTP_FALLBACK, accentColor: '#35B957' })
        this.ActionButton('开始测试')
        ProgressPanel({ title: '测试进度', progress: this.progress, current: this.running ? '正在测试目标' : '已完成', scanned: this.successCount, total: this.targets.length, accentColor: '#35B957' })
        this.LatencyTargetPanel()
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

  updateDisplayItem(index: number, status: string, durationText: string): void {
    const nextItems: Array<LatencyDisplayItem> = [];
    this.displayItems.forEach((item: LatencyDisplayItem, itemIndex: number) => {
      const next = new LatencyDisplayItem(new LatencyTarget(item.category, item.name, item.host));
      next.status = itemIndex === index ? status : item.status;
      next.durationText = itemIndex === index ? durationText : item.durationText;
      nextItems.push(next);
    });
    this.displayItems = nextItems;
  }

  @Builder
  LatencyTargetPanel() {
    Column({ space: 12 }) {
      Row() {
        Text('测试目标')
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor('#F3F4F6')
          .layoutWeight(1)
        Text(`${this.displayItems.length} 项`)
          .fontSize(11)
          .fontColor('#35B957')
      }
      .width('100%')

      Grid() {
        ForEach(this.displayItems, (item: LatencyDisplayItem) => {
          GridItem() {
            Column({ space: 5 }) {
              Row() {
                Text(item.name)
                  .fontSize(13)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#F5F6F8')
                  .layoutWeight(1)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Text(item.durationText)
                  .fontSize(12)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(item.status === '失败' ? '#FF9A62' : '#35B957')
              }
              .width('100%')

              Text(item.host)
                .fontSize(10)
                .fontColor('#8F949D')
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%')

              Text(item.category)
                .fontSize(10)
                .fontColor('#A7ABB4')
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%')
            }
            .width('100%')
            .height(82)
            .padding(10)
            .justifyContent(FlexAlign.Center)
            .backgroundColor('#17181B')
            .borderRadius(12)
            .border({ width: 1, color: item.status === '测试中' ? '#35B95788' : '#34363C' })
          }
        }, (item: LatencyDisplayItem) => item.host)
      }
      .columnsTemplate('1fr 1fr')
      .columnsGap(8)
      .rowsGap(8)
      .width('100%')
    }
    .width('100%')
    .padding(14)
    .backgroundColor('#25272C')
    .borderRadius(18)
    .border({ width: 1, color: '#363940' })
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
      .borderRadius(12)
      .onClick(() => {
        this.run();
      })
  }
}
