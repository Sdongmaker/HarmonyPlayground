import router from '@ohos.router';
import { AppColors } from '../../theme/AppTheme';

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
      Row({ space: 12 }) {
        Text('‹')
          .fontSize(34)
          .fontColor(this.accentColor)
          .width(44)
          .height(44)
          .textAlign(TextAlign.Center)
          .backgroundColor('#FFFFFF')
          .borderRadius(22)
          .onClick(() => {
            router.back();
          })

        Column({ space: 3 }) {
          Text(this.title)
            .fontSize(22)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppColors.textPrimary)
          Text(this.subtitle)
            .fontSize(12)
            .fontColor(AppColors.textSecondary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 14, bottom: 12 })
      .backgroundColor(AppColors.surface)
      .border({ width: { bottom: 1 }, color: AppColors.border })

      Scroll() {
        Column({ space: 14 }) {
          this.content()
        }
        .width('100%')
        .padding(16)
      }
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(AppColors.background)
  }
}
