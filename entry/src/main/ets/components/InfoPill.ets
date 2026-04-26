import { AppRadius } from '../theme/AppTheme';

@Component
export struct InfoPill {
  label: string = '';
  color: string = '#18B96B';

  build() {
    Text(this.label)
      .fontSize(12)
      .fontWeight(FontWeight.Bold)
      .fontColor('#FFFFFF')
      .padding({ left: 9, right: 9, top: 5, bottom: 5 })
      .backgroundColor(this.color)
      .borderRadius(AppRadius.sm)
  }
}
