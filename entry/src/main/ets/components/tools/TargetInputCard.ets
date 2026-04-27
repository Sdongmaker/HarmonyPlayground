import { AppColors, AppRadius } from '../../theme/AppTheme';

@Component
export struct TargetInputCard {
  title: string = '目标';
  placeholder: string = '请输入目标地址';
  @Link target: string;
  showPort: boolean = false;
  @Link port: string;

  build() {
    Column({ space: 10 }) {
      Text(this.title)
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor(AppColors.textPrimary)
        .width('100%')

      TextInput({ placeholder: this.placeholder, text: this.target })
        .height(44)
        .fontSize(15)
        .fontColor(AppColors.textPrimary)
        .placeholderColor(AppColors.textTertiary)
        .backgroundColor(AppColors.background)
        .borderRadius(AppRadius.md)
        .padding({ left: 12, right: 12 })
        .onChange((value: string) => {
          this.target = value;
        })

      if (this.showPort) {
        TextInput({ placeholder: '端口，例如 443', text: this.port })
          .height(44)
          .fontSize(15)
          .fontColor(AppColors.textPrimary)
          .placeholderColor(AppColors.textTertiary)
          .backgroundColor(AppColors.background)
          .borderRadius(AppRadius.md)
          .padding({ left: 12, right: 12 })
          .type(InputType.Number)
          .onChange((value: string) => {
            this.port = value;
          })
      }
    }
    .width('100%')
    .padding(16)
    .backgroundColor(AppColors.surface)
    .borderRadius(AppRadius.lg)
    .border({ width: 1, color: AppColors.border })
  }
}
