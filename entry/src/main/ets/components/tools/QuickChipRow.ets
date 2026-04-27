import { AppColors, AppRadius } from '../../theme/AppTheme';

@Component
export struct QuickChipRow {
  items: Array<string> = [];
  accentColor: string = AppColors.primary;
  onSelect: (value: string) => void = () => {};

  build() {
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(this.items, (item: string) => {
        Text(item)
          .fontSize(12)
          .fontColor(this.accentColor)
          .padding({ left: 12, right: 12, top: 7, bottom: 7 })
          .backgroundColor('#F4F8FF')
          .borderRadius(AppRadius.sm)
          .border({ width: 1, color: `${this.accentColor}33` })
          .margin({ right: 8, bottom: 8 })
          .onClick(() => {
            this.onSelect(item);
          })
      }, (item: string) => item)
    }
    .width('100%')
  }
}
