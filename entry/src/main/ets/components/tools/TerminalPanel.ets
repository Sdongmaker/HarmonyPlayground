import { AppColors, AppRadius } from '../../theme/AppTheme';

@Component
export struct TerminalPanel {
  title: string = '执行输出';
  command: string = '';
  logs: Array<string> = [];
  accentColor: string = AppColors.primary;

  build() {
    Column({ space: 12 }) {
      Row() {
        Text(this.title)
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor('#F3F4F6')
          .layoutWeight(1)
        Text('Terminal')
          .fontSize(11)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.accentColor)
      }
      .width('100%')

      Column({ space: 8 }) {
        if (this.command.length > 0) {
          Text(`$ ${this.command}`)
            .fontSize(12)
            .fontColor(this.accentColor)
            .fontFamily('monospace')
            .width('100%')
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }

        Scroll() {
          Column({ space: 6 }) {
            if (this.logs.length === 0) {
              Text('等待执行...')
                .fontSize(12)
                .fontColor('#7C828B')
                .fontFamily('monospace')
                .width('100%')
            } else {
              ForEach(this.logs, (log: string) => {
                Text(log)
                  .fontSize(12)
                  .fontColor('#87F59A')
                  .fontFamily('monospace')
                  .lineHeight(18)
                  .width('100%')
              }, (log: string, index: number) => `${index}-${log}`)
            }
          }
          .width('100%')
        }
        .width('100%')
        .height(188)
      }
      .width('100%')
      .padding(12)
      .backgroundColor('#101114')
      .borderRadius(12)
      .border({ width: 1, color: '#2A2C31' })
    }
    .width('100%')
    .padding(14)
    .backgroundColor('#25272C')
    .borderRadius(AppRadius.md)
    .border({ width: 1, color: '#363940' })
  }
}
