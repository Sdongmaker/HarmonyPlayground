import { AppColors, AppRadius } from '../../theme/AppTheme';

export class ResultStatItem {
  label: string = '';
  value: string = '';
  color: string = AppColors.primary;

  constructor(label: string, value: string, color: string = AppColors.primary) {
    this.label = label;
    this.value = value;
    this.color = color;
  }
}

@Component
export struct ResultStatGrid {
  items: Array<ResultStatItem> = [];

  build() {
    Grid() {
      ForEach(this.items, (item: ResultStatItem) => {
        GridItem() {
          Column({ space: 6 }) {
            Text(item.value)
              .fontSize(20)
              .fontWeight(FontWeight.Bold)
              .fontColor(item.color)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(item.label)
              .fontSize(11)
              .fontColor(AppColors.textSecondary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .width('100%')
          .padding(12)
          .backgroundColor(AppColors.surface)
          .borderRadius(AppRadius.md)
          .border({ width: 1, color: AppColors.border })
        }
      }, (item: ResultStatItem, index: number) => `${index}-${item.label}`)
    }
    .columnsTemplate('1fr 1fr')
    .columnsGap(10)
    .rowsGap(10)
    .width('100%')
  }
}
