import { AppColors, AppRadius } from '../../theme/AppTheme';

@Component
export struct TargetInputCard {
  title: string = '目标';
  placeholder: string = '请输入目标地址';
  @Link target: string;
  showPort: boolean = false;
  @Link port: string;

  build() {
    Column({ space: 12 }) {
      Row() {
        Text(this.title)
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor('#F3F4F6')
          .layoutWeight(1)
        Text('TARGET')
          .fontSize(10)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.showPort ? '#8F949D' : AppColors.textTertiary)
      }
      .width('100%')

      Row({ space: 8 }) {
        TextInput({ placeholder: this.placeholder, text: this.target })
          .height(50)
          .fontSize(16)
          .fontColor('#F7F8FA')
          .placeholderColor('#6F747D')
          .backgroundColor('#151619')
          .borderRadius(12)
          .padding({ left: 12, right: 12 })
          .border({ width: 1, color: '#34363C' })
          .layoutWeight(1)
          .onChange((value: string) => {
            this.target = value;
          })

        if (this.target.length > 0) {
          Text('×')
            .fontSize(18)
            .fontColor('#CDD1D7')
            .width(42)
            .height(50)
            .textAlign(TextAlign.Center)
            .backgroundColor('#151619')
            .borderRadius(12)
            .border({ width: 1, color: '#34363C' })
            .onClick(() => {
              this.target = '';
            })
        }

        if (this.showPort) {
          TextInput({ placeholder: '端口', text: this.port })
            .width(78)
            .height(50)
            .fontSize(15)
            .fontColor('#F7F8FA')
            .placeholderColor('#6F747D')
            .backgroundColor('#151619')
            .borderRadius(12)
            .padding({ left: 10, right: 10 })
            .border({ width: 1, color: '#34363C' })
            .type(InputType.Number)
            .onChange((value: string) => {
              this.port = value;
            })
        }
      }
      .width('100%')
    }
    .width('100%')
    .padding(14)
    .backgroundColor('#25272C')
    .borderRadius(AppRadius.md)
    .border({ width: 1, color: '#363940' })
  }
}
