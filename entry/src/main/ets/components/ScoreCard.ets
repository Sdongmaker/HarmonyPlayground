import { AppColors, AppRadius, getScoreTint } from '../theme/AppTheme';

@Component
export struct ScoreCard {
  @Prop label: string = '';
  @Prop value: number = -1;
  @Prop color: string = AppColors.green;
  @Prop hint: string = '';

  build() {
    Row({ space: 10 }) {
      Column({ space: 2 }) {
        Text(this.label)
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor('#182A21')
        Text(this.hint)
          .fontSize(10)
          .fontColor('#8B9691')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Column({ space: 0 }) {
        Text(this.value < 0 ? '?' : this.value.toString())
          .fontSize(28)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.color)
        Text('分')
          .fontSize(10)
          .fontColor(AppColors.textTertiary)
      }
      .alignItems(HorizontalAlign.Center)
      .justifyContent(FlexAlign.Center)
      .width(50)
      .height(58)
      .backgroundColor(getScoreTint(this.color))
      .borderRadius(18)
    }
    .layoutWeight(1)
    .height('100%')
    .padding({ left: 14, right: 12, top: 14, bottom: 14 })
    .backgroundColor(AppColors.surface)
    .borderRadius(AppRadius.lg)
    .border({ width: 1, color: AppColors.border })
    .shadow({ radius: 10, color: '#0D10251B', offsetY: 3 })
  }
}
