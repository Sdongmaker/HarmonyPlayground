import { AppColors, AppRadius } from '../../theme/AppTheme';

@Component
export struct WarningNotice {
  title: string = '能力说明';
  message: string = '';
  accentColor: string = AppColors.orange;

  build() {
    Row({ space: 10 }) {
      Text('!')
        .fontSize(15)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.accentColor)
        .width(26)
        .height(26)
        .textAlign(TextAlign.Center)
        .backgroundColor('#FFF7E6')
        .borderRadius(13)

      Column({ space: 4 }) {
        Text(this.title)
          .fontSize(14)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.textPrimary)
        Text(this.message)
          .fontSize(12)
          .fontColor(AppColors.textSecondary)
          .lineHeight(18)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding(14)
    .backgroundColor(AppColors.surface)
    .borderRadius(AppRadius.lg)
    .border({ width: 1, color: `${this.accentColor}33` })
  }
}
