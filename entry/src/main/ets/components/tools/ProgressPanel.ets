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
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor('#F3F4F6')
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
        .backgroundColor('#151619')

      Row() {
        Text(this.current.length > 0 ? this.current : '等待开始')
          .fontSize(12)
          .fontColor('#A7ABB4')
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.total > 0) {
          Text(`${this.scanned}/${this.total}`)
            .fontSize(12)
            .fontColor('#7F858F')
        }
      }
      .width('100%')
    }
    .width('100%')
    .padding(14)
    .backgroundColor('#25272C')
    .borderRadius(AppRadius.md)
    .border({ width: 1, color: '#363940' })
  }
}
