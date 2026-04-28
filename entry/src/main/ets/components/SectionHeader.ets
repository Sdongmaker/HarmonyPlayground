import { AppColors } from '../theme/AppTheme';

@Component
export struct SectionHeader {
  @Prop
  title: string = '';
  @Prop
  caption: string = '';

  build() {
    Column({ space: 5 }) {
      Text(this.title)
        .fontSize(24)
        .fontWeight(FontWeight.Bold)
        .fontColor('#10251B')
      Text(this.caption)
        .fontSize(13)
        .fontColor(AppColors.textSecondary)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }
}
