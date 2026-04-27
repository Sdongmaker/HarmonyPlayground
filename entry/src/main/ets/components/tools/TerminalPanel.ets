import { AppColors, AppRadius } from '../../theme/AppTheme';

@Component
export struct TerminalPanel {
  title: string = '执行输出';
  command: string = '';
  logs: Array<string> = [];
  accentColor: string = AppColors.primary;

  build() {
    Column({ space: 10 }) {
      Row() {
        Text(this.title)
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.textPrimary)
          .layoutWeight(1)
        Text('Terminal')
          .fontSize(11)
          .fontColor(this.accentColor)
      }
      .width('100%')

      if (this.command.length > 0) {
        Text(`$ ${this.command}`)
          .fontSize(12)
          .fontColor('#D7E8FF')
          .fontFamily('monospace')
          .width('100%')
          .padding(10)
          .backgroundColor('#101827')
          .borderRadius(AppRadius.sm)
      }

      Column({ space: 6 }) {
        if (this.logs.length === 0) {
          Text('等待执行...')
            .fontSize(12)
            .fontColor('#9CA3AF')
            .fontFamily('monospace')
            .width('100%')
        } else {
          ForEach(this.logs, (log: string) => {
            Text(log)
              .fontSize(12)
              .fontColor('#D1D5DB')
              .fontFamily('monospace')
              .width('100%')
          }, (log: string, index: number) => `${index}-${log}`)
        }
      }
      .width('100%')
      .padding(12)
      .backgroundColor('#111827')
      .borderRadius(AppRadius.md)
    }
    .width('100%')
    .padding(16)
    .backgroundColor(AppColors.surface)
    .borderRadius(AppRadius.lg)
    .border({ width: 1, color: AppColors.border })
  }
}
