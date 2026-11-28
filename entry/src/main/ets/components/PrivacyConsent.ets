@ComponentV2
export struct PrivacyConsentDialog {
  @Param onAccept: () => void = () => {};
  @Param onDecline: () => void = () => {};
  @Param onOpenLegal: (kind: string) => void = (kind: string) => {};

  build() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor($r('app.color.mask'))
        .backdropBlur(12)

      Column({ space: 16 }) {
        Row({ space: 10 }) {
          Image($r('app.media.startIcon'))
            .width(42)
            .height(42)
            .borderRadius(11)
          Column({ space: 2 }) {
            Text('欢迎使用密记 MeetScribe')
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_primary'))
            Text('敏感内容不出设备的会议转写与公文助手')
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
              .maxLines(1)
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')

        Column({ space: 10 }) {
          Text('温馨提示')
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
          Text('密记使用 HarmonyOS 端侧离线语音引擎处理会议录音，音频、转写与纪要默认由设备硬件密钥加密保存在本机，不会上传到任何服务器。')
            .fontSize(13)
            .lineHeight(21)
            .fontColor($r('app.color.text_secondary'))
          Text('仅当你点击「开始录音」时申请麦克风权限；点击待办「加入日历」时才申请日历权限。你可以随时在系统设置中撤回。')
            .fontSize(13)
            .lineHeight(21)
            .fontColor($r('app.color.text_secondary'))
          Text() {
            Span('继续前请阅读并同意 ')
            Span('《用户协议》')
              .fontColor($r('app.color.brand_primary'))
              .onClick(() => this.onOpenLegal('terms'))
            Span(' 与 ')
            Span('《隐私政策》')
              .fontColor($r('app.color.brand_primary'))
              .onClick(() => this.onOpenLegal('privacy'))
            Span('。')
          }
          .fontSize(13)
          .lineHeight(21)
          .fontColor($r('app.color.text_secondary'))
        }
        .width('100%')
        .padding(14)
        .borderRadius(14)
        .backgroundColor($r('app.color.bg_surface'))
        .border({ width: 0.5, color: $r('app.color.border_hairline') })
        .alignItems(HorizontalAlign.Start)

        Row({ space: 12 }) {
          Button('不同意并退出')
            .layoutWeight(1)
            .height(44)
            .fontSize(14)
            .fontColor($r('app.color.text_secondary'))
            .backgroundColor($r('app.color.fill_quaternary'))
            .borderRadius(12)
            .onClick(() => this.onDecline())
          Button('同意并继续')
            .layoutWeight(1)
            .height(44)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(Color.White)
            .backgroundColor($r('app.color.brand_primary'))
            .borderRadius(12)
            .onClick(() => this.onAccept())
        }
        .width('100%')
      }
      .width('88%')
      .constraintSize({ maxWidth: 440 })
      .padding(22)
      .borderRadius(22)
      .backgroundColor($r('app.color.bg_elevated'))
      .shadow({ radius: 30, color: '#33000000', offsetX: 0, offsetY: 12 })
    }
    .width('100%')
    .height('100%')
  }
}

@ComponentV2
export struct OnboardingOverlay {
  @Param onDone: () => void = () => {};
  @Local step: number = 0;

  private titles: string[] = ['全离线转写', '一键规范公文', '折叠屏双栏精修'];
  private descs: string[] = [
    '飞行模式也能实时出字，音频与文字只存在本机，敏感会议敢放心录。',
    '会议结束自动按 GB/T 9704 版式生成纪要、红头通知与讲话提纲，可导出 Word 与 PDF。',
    '手机、折叠屏、平板与鸿蒙 PC 一套体验，左边听原声，右边改文稿。'
  ];
  private icons: Resource[] = [$r('app.media.ic_mic'), $r('app.media.ic_doc'), $r('app.media.ic_wave')];

  build() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor($r('app.color.mask'))
        .backdropBlur(8)

      Column({ space: 18 }) {
        Stack() {
          Image(this.icons[this.step])
            .width(30)
            .height(30)
            .fillColor($r('app.color.brand_primary'))
        }
        .width(66)
        .height(66)
        .borderRadius(22)
        .backgroundColor($r('app.color.brand_soft'))
        .alignContent(Alignment.Center)

        Text(this.titles[this.step])
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
        Text(this.descs[this.step])
          .fontSize(14)
          .lineHeight(23)
          .fontColor($r('app.color.text_secondary'))
          .textAlign(TextAlign.Center)

        Row({ space: 6 }) {
          ForEach([0, 1, 2], (index: number) => {
            Row()
              .width(index === this.step ? 18 : 6)
              .height(6)
              .borderRadius(3)
              .backgroundColor(index === this.step ? $r('app.color.brand_primary') : $r('app.color.fill_strong'))
          }, (index: number) => `${index}`)
        }
        .margin({ top: 4 })

        Button(this.step === 2 ? '开始使用' : '下一步')
          .width('100%')
          .height(44)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(Color.White)
          .backgroundColor($r('app.color.brand_primary'))
          .borderRadius(12)
          .onClick(() => {
            if (this.step < 2) this.step++;
            else this.onDone();
          })
      }
      .width('84%')
      .constraintSize({ maxWidth: 400 })
      .padding({ left: 24, right: 24, top: 30, bottom: 22 })
      .borderRadius(24)
      .backgroundColor($r('app.color.bg_elevated'))
      .alignItems(HorizontalAlign.Center)
    }
    .width('100%')
    .height('100%')
  }
}
