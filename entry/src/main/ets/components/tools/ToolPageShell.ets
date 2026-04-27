import { AppColors } from '../../theme/AppTheme';

const ToolDarkBg: string = '#17181B';
const ToolDarkHeader: string = '#202125';
const ToolDarkControl: string = '#2A2C31';
const ToolDarkBorder: string = '#35373D';
const ToolMutedText: string = '#A7ABB4';

@Component
export struct ToolPageShell {
  title: string = '';
  subtitle: string = '';
  accentColor: string = AppColors.primary;
  @BuilderParam content: () => void = this.DefaultContent;

  @Builder
  DefaultContent() {
  }

  build() {
    Column() {
      Row({ space: 10 }) {
        Text('‹')
          .fontSize(30)
          .fontColor('#FFFFFF')
          .width(40)
          .height(40)
          .textAlign(TextAlign.Center)
          .backgroundColor(ToolDarkControl)
          .borderRadius(20)
          .border({ width: 1, color: ToolDarkBorder })
          .onClick(() => {
            this.getUIContext().getRouter().back();
          })

        Column({ space: 5 }) {
          Text(this.title)
            .fontSize(19)
            .fontWeight(FontWeight.Bold)
            .fontColor('#F5F6F8')
            .textAlign(TextAlign.Center)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.subtitle)
            .fontSize(11)
            .fontColor(ToolMutedText)
            .textAlign(TextAlign.Center)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Center)

        Text('i')
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.accentColor)
          .width(40)
          .height(40)
          .textAlign(TextAlign.Center)
          .backgroundColor(ToolDarkControl)
          .borderRadius(20)
          .border({ width: 1, color: ToolDarkBorder })
      }
      .width('100%')
      .height(74)
      .padding({ left: 14, right: 14, top: 10, bottom: 10 })
      .backgroundColor(ToolDarkHeader)
      .border({ width: { bottom: 1 }, color: ToolDarkBorder })

      Scroll() {
        Column({ space: 14 }) {
          this.content()
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 14, bottom: 24 })
      }
      .layoutWeight(1)
      .backgroundColor(ToolDarkBg)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(ToolDarkBg)
  }
}
