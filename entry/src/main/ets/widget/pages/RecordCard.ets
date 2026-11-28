const storage = new LocalStorage();

/**
 * 2x2「一键会议记录」卡片。
 * 有录音时显示呼吸红点与计时；无录音时直接给出一枚克制的录音按钮。
 */
@Entry(storage)
@Component
struct RecordCard {
  @LocalStorageProp('hasRecent') hasRecent: boolean = false;
  @LocalStorageProp('recentTitle') recentTitle: string = '还没有会议记录';
  @LocalStorageProp('recentMeta') recentMeta: string = '点按开始第一场会议';
  @LocalStorageProp('isRecording') isRecording: boolean = false;
  @LocalStorageProp('elapsedText') elapsedText: string = '00:00:00';
  @LocalStorageProp('latestLine') latestLine: string = '';

  build() {
    Column({ space: 8 }) {
      Row({ space: 6 }) {
        Text('密记')
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
        Image($r('app.media.ic_lock'))
          .width(11)
          .height(11)
          .fillColor($r('app.color.text_tertiary'))
        Blank()
        if (this.isRecording) {
          Circle({ width: 6, height: 6 }).fill($r('app.color.record_red'))
          Text(this.elapsedText)
            .fontSize(10)
            .fontColor($r('app.color.text_secondary'))
        }
      }
      .width('100%')

      Stack() {
        Circle({ width: 48, height: 48 })
          .fill($r('app.color.record_soft'))
        Image($r('app.media.ic_mic'))
          .width(22)
          .height(22)
          .fillColor($r('app.color.record_red'))
      }
      .width(52)
      .height(52)
      .onClick(() => {
        postCardAction(this, {
          action: 'router',
          abilityName: 'EntryAbility',
          params: { menuCode: 'start_record' }
        });
      })

      Column({ space: 2 }) {
        Text(this.recentTitle)
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        Text(this.isRecording ? '端侧录音中 · 数据不出设备' : this.recentMeta)
          .fontSize(9.5)
          .fontColor($r('app.color.text_tertiary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .onClick(() => {
        postCardAction(this, {
          action: 'router',
          abilityName: 'EntryAbility',
          params: { menuCode: 'start_record' }
        });
      })
    }
    .width('100%')
    .height('100%')
    .padding(12)
    .justifyContent(FlexAlign.SpaceBetween)
    .backgroundColor($r('app.color.bg_surface'))
    .borderRadius(16)
  }
}
