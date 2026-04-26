import { ToolItem } from '../models/AppModels';
import { AppColors, AppRadius } from '../theme/AppTheme';

@Component
export struct ToolCard {
  item: ToolItem = new ToolItem('', '', '', AppColors.green);

  build() {
    Row({ space: 10 }) {
      Stack({ alignContent: Alignment.Center }) {
        Circle()
          .width(42)
          .height(42)
          .fill(this.item.available ? this.item.accentColor : '#DDE4E0')
          .opacity(this.item.available ? 0.14 : 0.55)
        Text(this.item.icon)
          .fontSize(this.item.icon.length > 2 ? 11 : 17)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.item.available ? this.item.accentColor : '#AAB2AE')
      }
      .width(46)
      .height(46)

      Column({ space: 4 }) {
        Text(this.item.title)
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.item.available ? AppColors.textPrimary : AppColors.disabledText)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        Text(this.item.available ? this.item.description : '需权限或真机支持')
          .fontSize(11)
          .fontColor(this.item.available ? AppColors.textSecondary : '#B9C0BD')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .layoutWeight(1)
    .height('100%')
    .padding({ left: 12, right: 10, top: 10, bottom: 10 })
    .backgroundColor(this.item.available ? AppColors.surface : AppColors.disabledSurface)
    .borderRadius(AppRadius.lg)
    .border({ width: 1, color: this.item.available ? AppColors.border : '#E9EEEB' })
    .shadow({ radius: this.item.available ? 8 : 0, color: '#0F10251B', offsetY: 2 })
    .opacity(this.item.available ? 1 : 0.86)
  }
}
