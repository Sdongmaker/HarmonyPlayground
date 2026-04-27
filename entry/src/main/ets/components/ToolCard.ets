import { ToolItem } from '../models/AppModels';
import { AppColors } from '../theme/AppTheme';

@Component
export struct ToolCard {
  item: ToolItem = new ToolItem('', '', '', AppColors.green);

  build() {
    Row({ space: 8 }) {
      Stack({ alignContent: Alignment.Center }) {
        Circle()
          .width(34)
          .height(34)
          .fill(this.item.available ? this.item.accentColor : '#DDE4E0')
          .opacity(this.item.available ? 0.14 : 0.55)
        Text(this.item.icon)
          .fontSize(this.item.icon.length > 2 ? 10 : 14)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.item.available ? this.item.accentColor : '#AAB2AE')
      }
      .width(38)
      .height(38)

      Column({ space: 2 }) {
        Text(this.item.title)
          .fontSize(14)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.item.available ? AppColors.textPrimary : AppColors.disabledText)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        Text(this.item.available ? this.item.description : '需权限或真机支持')
          .fontSize(10)
          .fontColor(this.item.available ? AppColors.textSecondary : '#B9C0BD')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .height('100%')
    .padding({ left: 9, right: 8, top: 8, bottom: 8 })
    .backgroundColor(this.item.available ? AppColors.surface : AppColors.disabledSurface)
    .borderRadius(18)
    .border({ width: 1, color: this.item.available ? AppColors.border : '#E9EEEB' })
    .shadow({ radius: this.item.available ? 5 : 0, color: '#0F102514', offsetY: 1 })
    .opacity(this.item.available ? 1 : 0.86)
  }
}
