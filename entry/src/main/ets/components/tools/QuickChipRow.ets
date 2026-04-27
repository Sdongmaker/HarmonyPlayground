import { AppColors } from '../../theme/AppTheme';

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
          .fontWeight(FontWeight.Medium)
          .fontColor(this.accentColor)
          .padding({ left: 11, right: 11, top: 7, bottom: 7 })
          .backgroundColor('#24262A')
          .borderRadius(13)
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
