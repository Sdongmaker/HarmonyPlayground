import { ToolItem } from '../models/AppModels';
import { AppColors } from '../theme/AppTheme';

@Component
export struct ToolCard {
  item: ToolItem = new ToolItem('', '', '', AppColors.green);

  build() {
    Row({ space: 6 }) {
      Stack({ alignContent: Alignment.Center }) {
        Circle()
          .width(26)
          .height(26)
          .fill(this.item.available ? this.item.accentColor : '#DDE4E0')
          .opacity(this.item.available ? 0.13 : 0.52)
        Text(this.item.icon)
          .fontSize(this.item.icon.length > 2 ? 9 : 12)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.item.available ? this.item.accentColor : '#AAB2AE')
      }
      .width(30)
      .height(30)

      Column({ space: 1 }) {
        Text(this.item.title)
          .fontSize(12)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.item.available ? AppColors.textPrimary : AppColors.disabledText)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        Text(this.item.available ? this.item.description : '需权限或真机支持')
          .fontSize(9)
          .fontColor(this.item.available ? AppColors.textSecondary : '#B9C0BD')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .height('100%')
    .padding({ left: 7, right: 6, top: 5, bottom: 5 })
    .backgroundColor(this.item.available ? AppColors.surface : AppColors.disabledSurface)
    .borderRadius(12)
    .border({ width: 1, color: this.item.available ? AppColors.border : '#E9EEEB' })
    .shadow({ radius: this.item.available ? 2 : 0, color: '#0F10250D', offsetY: 1 })
    .opacity(this.item.available ? 1 : 0.86)
  }
}
