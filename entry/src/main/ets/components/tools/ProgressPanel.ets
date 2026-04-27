import { AppColors, AppRadius } from '../../theme/AppTheme';

@Component
export struct ProgressPanel {
  title: string = '执行进度';
  progress: number = 0;
  current: string = '';
  scanned: number = 0;
  total: number = 0;
  accentColor: string = AppColors.primary;

  build() {
    Column({ space: 10 }) {
      Row() {
        Text(this.title)
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.textPrimary)
          .layoutWeight(1)
        Text(`${this.progress}%`)
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.accentColor)
      }
      .width('100%')

      Progress({ value: this.progress, total: 100, type: ProgressType.Linear })
        .width('100%')
        .height(8)
        .color(this.accentColor)
        .backgroundColor(AppColors.background)

      Row() {
        Text(this.current.length > 0 ? this.current : '等待开始')
          .fontSize(12)
          .fontColor(AppColors.textSecondary)
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.total > 0) {
          Text(`${this.scanned}/${this.total}`)
            .fontSize(12)
            .fontColor(AppColors.textTertiary)
        }
      }
      .width('100%')
    }
    .width('100%')
    .padding(16)
    .backgroundColor(AppColors.surface)
    .borderRadius(AppRadius.lg)
    .border({ width: 1, color: AppColors.border })
  }
}
