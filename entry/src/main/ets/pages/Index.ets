import { common } from '@kit.AbilityKit';
import { AppConstants } from '../common/Constants';
import { Formatters } from '../common/Formatters';
import { Layout } from '../common/Layout';
import { MeetingRecord, RecordingSnapshot } from '../common/Types';
import { AppStore } from '../services/AppStore';
import { MeetingsView } from '../components/MeetingsView';
import { OnboardingOverlay, PrivacyConsentDialog } from '../components/PrivacyConsent';
import { SettingsView } from '../components/SettingsView';
import { Sheets } from '../components/Sheets';
import { WorkbenchView } from '../components/Workbench';

@Entry
@ComponentV2
struct Index {
  @Local store: AppStore = AppStore.getInstance();

  aboutToAppear(): void {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    this.store.init(context).catch(() => {
    });
  }

  onPageShow(): void {
    if (this.store.settings.privacyAccepted) {
      this.store.executePendingLaunch().catch(() => {
      });
    }
  }

  onBackPress(): boolean {
    if (this.store.sheet !== 'none') {
      this.store.closeSheet();
      return true;
    }
    if (this.store.dialog !== 'none') {
      this.store.dialog = 'none';
      return true;
    }
    if (this.store.activeTab !== 0) {
      this.store.setTab(0);
      return true;
    }
    return false;
  }

  private sidebarWidth(): number {
    return Layout.sidebarWidth(this.store.currentBreakpoint);
  }

  private railMode(): boolean {
    return this.store.currentBreakpoint === 'md';
  }

  private sheetHeight(): SheetSize {
    const kind: string = this.store.sheet;
    if (kind === 'security' || kind === 'export' || kind === 'speaker' || kind === 'speakerMerge'
      || kind === 'meetingActions' || kind === 'intent') {
      return SheetSize.MEDIUM;
    }
    return SheetSize.LARGE;
  }

  private recoveryTitle(): string {
    const snapshot: RecordingSnapshot | null = this.store.pendingRecovery;
    if (!snapshot) return '未完成录音';
    for (let i = 0; i < this.store.meetings.length; i++) {
      if (this.store.meetings[i].id === snapshot.meetingId) return this.store.meetings[i].title;
    }
    return snapshot.title.length > 0 ? snapshot.title : '未完成录音';
  }

  private recoveryChunks(): number {
    const snapshot: RecordingSnapshot | null = this.store.pendingRecovery;
    return snapshot ? snapshot.chunkCount : 0;
  }

  private pendingMeetingTitle(): string {
    for (let i = 0; i < this.store.meetings.length; i++) {
      if (this.store.meetings[i].id === this.store.pendingDeleteId) return this.store.meetings[i].title;
    }
    return this.store.activeMeeting ? this.store.activeMeeting.title : '本场会议';
  }

  @Builder
  sheetBuilder() {
    Sheets({ store: this.store })
  }

  @Builder
  navItem(index: number, label: string, icon: Resource) {
    Row({ space: 10 }) {
      Image(icon)
        .width(19)
        .height(19)
        .fillColor(this.store.activeTab === index ? $r('app.color.brand_primary') : $r('app.color.text_secondary'))
      if (!this.railMode()) {
        Text(label)
          .fontSize(14)
          .fontWeight(this.store.activeTab === index ? FontWeight.Bold : FontWeight.Normal)
          .fontColor(this.store.activeTab === index ? $r('app.color.brand_primary') : $r('app.color.text_primary'))
      }
    }
    .width('100%')
    .height(44)
    .padding({ left: this.railMode() ? 0 : 14, right: this.railMode() ? 0 : 14 })
    .borderRadius(12)
    .justifyContent(this.railMode() ? FlexAlign.Center : FlexAlign.Start)
    .backgroundColor(this.store.activeTab === index ? $r('app.color.brand_soft') : Color.Transparent)
    .onClick(() => this.store.setTab(index))
  }

  @Builder
  sidebar() {
    Column() {
      Row({ space: 8 }) {
        Image($r('app.media.startIcon'))
          .width(34)
          .height(34)
          .borderRadius(9)
        if (!this.railMode()) {
          Column({ space: 1 }) {
            Text('密记')
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_primary'))
            Text('MeetScribe')
              .fontSize(10)
              .fontColor($r('app.color.text_tertiary'))
          }
          .alignItems(HorizontalAlign.Start)
        }
      }
      .width('100%')
      .height(56)
      .justifyContent(this.railMode() ? FlexAlign.Center : FlexAlign.Start)
      .padding({ left: this.railMode() ? 0 : 8 })

      this.navItem(0, '纪要', $r('app.media.ic_doc'))
      this.navItem(1, '工作台', $r('app.media.ic_wave'))
      this.navItem(2, '设置', $r('app.media.ic_settings'))

      Blank()

      if (!this.railMode()) {
        Column({ space: 3 }) {
          Text(this.store.isPro ? this.store.proLabel : '升级密记 Pro')
            .fontSize(12)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.store.isPro ? $r('app.color.brand_primary') : $r('app.color.text_primary'))
            .maxLines(1)
          Text(this.store.isPro ? '无限时长 · 全部模板' : '无限时长 / 无水印 Word')
            .fontSize(10.5)
            .fontColor($r('app.color.text_tertiary'))
            .maxLines(1)
        }
        .width('100%')
        .padding(12)
        .borderRadius(12)
        .backgroundColor($r('app.color.brand_faint'))
        .alignItems(HorizontalAlign.Start)
        .margin({ bottom: 10 })
        .onClick(() => this.store.openMembership())
      }

      Text(`v${AppConstants.VERSION_NAME}`)
        .fontSize(10)
        .fontColor($r('app.color.text_tertiary'))
        .margin({ bottom: 12 })
    }
    .width(this.sidebarWidth())
    .height('100%')
    .padding({ left: 10, right: 10, top: 8 })
    .backgroundColor($r('app.color.bg_surface'))
    .border({ width: { right: 0.5 }, color: $r('app.color.border_hairline') })
  }

  @Builder
  activeView() {
    if (this.store.activeTab === 0) {
      MeetingsView({ store: this.store })
    } else if (this.store.activeTab === 1) {
      WorkbenchView({ store: this.store })
    } else {
      SettingsView({ store: this.store })
    }
  }

  @Builder
  bottomTab(index: number, label: string, icon: Resource) {
    Column({ space: 3 }) {
      Image(icon)
        .width(24)
        .height(24)
        .fillColor(this.store.activeTab === index ? $r('app.color.brand_primary') : $r('app.color.text_tertiary'))
      Text(label)
        .fontSize(11)
        .fontWeight(this.store.activeTab === index ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(this.store.activeTab === index ? $r('app.color.brand_primary') : $r('app.color.text_tertiary'))
    }
    .layoutWeight(1)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .accessibilityText(label)
    .onClick(() => this.store.setTab(index))
  }

  @Builder
  dialogButton(label: string, primary: boolean, danger: boolean, onTap: () => void) {
    Button(label)
      .layoutWeight(1)
      .height(42)
      .fontSize(13.5)
      .fontWeight(primary ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(primary ? (danger ? $r('app.color.record_red') : Color.White)
        : $r('app.color.text_secondary'))
      .backgroundColor(primary ? (danger ? $r('app.color.record_soft') : $r('app.color.brand_primary'))
        : $r('app.color.fill_quaternary'))
      .borderRadius(11)
      .onClick(() => onTap())
  }

  @Builder
  dialogCard(title: string, message: string) {
    Column({ space: 14 }) {
      Text(title)
        .fontSize(17)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_primary'))
        .textAlign(TextAlign.Center)
        .width('100%')
      Text(message)
        .fontSize(13.5)
        .lineHeight(22)
        .fontColor($r('app.color.text_secondary'))
        .width('100%')
    }
    .width('100%')
  }

  @Builder
  dialogSheet() {
    Column({ space: 16 }) {
      if (this.store.dialog === 'wipe') {
        this.dialogCard('抹除全部本地数据', '此操作将不可逆销毁本机全部加密录音分片、转写记录与公文文稿，且无法恢复。确认继续吗？')
        Row({ space: 10 }) {
          this.dialogButton('取消', false, false, () => { this.store.dialog = 'none'; })
          this.dialogButton('确认抹除', true, true, () => { this.store.wipeAll(); })
        }
        .width('100%')
      } else if (this.store.dialog === 'deleteMeeting') {
        this.dialogCard('删除会议', `确认删除「${this.pendingMeetingTitle()}」？加密音频分片与转写、公文都会一并删除。`)
        Row({ space: 10 }) {
          this.dialogButton('取消', false, false, () => { this.store.dialog = 'none'; })
          this.dialogButton('删除', true, true, () => { this.store.deleteMeeting(this.store.pendingDeleteId); })
        }
        .width('100%')
      } else if (this.store.dialog === 'recovery') {
        this.dialogCard('发现未完成的会议录音',
          `「${this.recoveryTitle()}」已加密分片落盘 ${this.recoveryChunks()} 段，可恢复继续整理。`)
        Row({ space: 10 }) {
          this.dialogButton('丢弃', false, true, () => { this.store.discardPending(); })
          this.dialogButton('恢复', true, false, () => { this.store.recoverPending(); })
        }
        .width('100%')
      } else if (this.store.dialog === 'permissionDenied') {
        this.dialogCard('需要麦克风权限', '未获得麦克风权限，无法开始端侧录音。你仍可查看已有会议与示例，并在系统设置中重新开启权限。')
        Row({ space: 10 }) {
          this.dialogButton('知道了', true, false, () => { this.store.dialog = 'none'; })
        }
        .width('100%')
      } else if (this.store.dialog === 'consent') {
        this.dialogCard('温馨提示', '密记采用端侧离线语音引擎处理会议录音，音频与纪要默认使用设备硬件密钥加密保存在本机，仅在录音时调用麦克风权限。')
        Text() {
          Span('查看 ')
          Span('《用户协议》')
            .fontColor($r('app.color.brand_primary'))
            .onClick(() => {
              this.store.dialog = 'none';
              this.store.openLegal('terms');
            })
          Span(' 与 ')
          Span('《隐私政策》')
            .fontColor($r('app.color.brand_primary'))
            .onClick(() => {
              this.store.dialog = 'none';
              this.store.openLegal('privacy');
            })
        }
        .fontSize(13)
        .fontColor($r('app.color.text_secondary'))
        .width('100%')
        Row({ space: 10 }) {
          this.dialogButton('关闭', false, false, () => { this.store.dialog = 'none'; })
          if (!this.store.settings.privacyAccepted) {
            this.dialogButton('同意并继续', true, false, () => {
              this.store.dialog = 'none';
              this.store.acceptPrivacy();
            })
          }
        }
        .width('100%')
      }
    }
    .width('100%')
    .padding({ left: 22, right: 22, top: 24, bottom: 24 })
  }

  @Builder
  dialogOverlay() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor($r('app.color.mask'))
        .onClick(() => {
        })

      if (this.store.dialog === 'wipe') {
        Column({ space: 14 }) {
          this.dialogCard('抹除全部本地数据', '此操作将不可逆销毁本机全部加密录音分片、转写记录与公文文稿，且无法恢复。确认继续吗？')
          Row({ space: 10 }) {
            this.dialogButton('取消', false, false, () => { this.store.dialog = 'none'; })
            this.dialogButton('确认抹除', true, true, () => { this.store.wipeAll(); })
          }
          .width('100%')
        }
        .width('86%')
        .constraintSize({ maxWidth: 400 })
        .padding(22)
        .borderRadius(22)
        .backgroundColor($r('app.color.bg_elevated'))
      } else if (this.store.dialog === 'deleteMeeting') {
        Column({ space: 14 }) {
          this.dialogCard('删除会议', `确认删除「${this.pendingMeetingTitle()}」？加密音频分片与转写、公文都会一并删除。`)
          Row({ space: 10 }) {
            this.dialogButton('取消', false, false, () => { this.store.dialog = 'none'; })
            this.dialogButton('删除', true, true, () => { this.store.deleteMeeting(this.store.pendingDeleteId); })
          }
          .width('100%')
        }
        .width('86%')
        .constraintSize({ maxWidth: 400 })
        .padding(22)
        .borderRadius(22)
        .backgroundColor($r('app.color.bg_elevated'))
      } else if (this.store.dialog === 'recovery') {
        Column({ space: 14 }) {
          this.dialogCard('发现未完成的会议录音',
            `「${this.recoveryTitle()}」已加密分片落盘 ${this.recoveryChunks()} 段，可恢复继续整理。`)
          Row({ space: 10 }) {
            this.dialogButton('丢弃', false, true, () => { this.store.discardPending(); })
            this.dialogButton('恢复', true, false, () => { this.store.recoverPending(); })
          }
          .width('100%')
        }
        .width('86%')
        .constraintSize({ maxWidth: 400 })
        .padding(22)
        .borderRadius(22)
        .backgroundColor($r('app.color.bg_elevated'))
      } else if (this.store.dialog === 'permissionDenied') {
        Column({ space: 14 }) {
          this.dialogCard('需要麦克风权限', '未获得麦克风权限，无法开始端侧录音。你仍可查看已有会议与示例，并在系统设置中重新开启权限。')
          Row({ space: 10 }) {
            this.dialogButton('知道了', true, false, () => { this.store.dialog = 'none'; })
          }
          .width('100%')
        }
        .width('86%')
        .constraintSize({ maxWidth: 400 })
        .padding(22)
        .borderRadius(22)
        .backgroundColor($r('app.color.bg_elevated'))
      } else if (this.store.dialog === 'consent') {
        Column({ space: 14 }) {
          this.dialogCard('温馨提示', '密记采用端侧离线语音引擎处理会议录音，音频与纪要默认使用设备硬件密钥加密保存在本机，仅在录音时调用麦克风权限。')
          Text() {
            Span('查看 ')
            Span('《用户协议》')
              .fontColor($r('app.color.brand_primary'))
              .onClick(() => {
                this.store.dialog = 'none';
                this.store.openLegal('terms');
              })
            Span(' 与 ')
            Span('《隐私政策》')
              .fontColor($r('app.color.brand_primary'))
              .onClick(() => {
                this.store.dialog = 'none';
                this.store.openLegal('privacy');
              })
          }
          .fontSize(13)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
          Row({ space: 10 }) {
            this.dialogButton('关闭', false, false, () => { this.store.dialog = 'none'; })
            if (!this.store.settings.privacyAccepted) {
              this.dialogButton('同意并继续', true, false, () => {
                this.store.dialog = 'none';
                this.store.acceptPrivacy();
              })
            }
          }
          .width('100%')
        }
        .width('86%')
        .constraintSize({ maxWidth: 400 })
        .padding(22)
        .borderRadius(22)
        .backgroundColor($r('app.color.bg_elevated'))
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  processingOverlay() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor($r('app.color.mask'))
      Column({ space: 12 }) {
        LoadingProgress()
          .width(34)
          .height(34)
          .color($r('app.color.brand_primary'))
        Text('正在端侧整理纪要')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
        Text('说话人分段 · 实体与待办抽取 · 公文排版')
          .fontSize(11.5)
          .fontColor($r('app.color.text_tertiary'))
      }
      .padding(24)
      .borderRadius(20)
      .backgroundColor($r('app.color.bg_elevated'))
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  privacySheet() {
    PrivacyConsentDialog({
      onAccept: () => { this.store.acceptPrivacy(); },
      onDecline: () => {
        const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
        context.terminateSelf();
      },
      onOpenLegal: (kind: string) => { this.store.openLegal(kind); }
    })
  }

  @Builder
  onboardingSheet() {
    OnboardingOverlay({ onDone: () => { this.store.completeOnboarding(); } })
  }

  private rootSheetVisible(): boolean {
    return this.store.sheet !== 'none'
      || (this.store.initialized && !this.store.settings.privacyAccepted)
      || this.store.showOnboarding
      || this.store.dialog !== 'none';
  }

  private rootSheetHeight(): SheetSize | number | string {
    if (this.store.initialized && !this.store.settings.privacyAccepted) return '86%';
    if (this.store.showOnboarding) return SheetSize.FIT_CONTENT;
    if (this.store.dialog !== 'none') return SheetSize.FIT_CONTENT;
    return this.sheetHeight();
  }

  @Builder
  rootSheet() {
    if (this.store.initialized && !this.store.settings.privacyAccepted) {
      this.privacySheet()
    } else if (this.store.showOnboarding) {
      this.onboardingSheet()
    } else if (this.store.dialog !== 'none') {
      this.dialogSheet()
    } else {
      this.sheetBuilder()
    }
  }

  build() {
    Stack() {
      if (Layout.useSidebar(this.store.currentBreakpoint)) {
        Row() {
          this.sidebar()
          Column() {
            this.activeView()
          }
          .layoutWeight(1)
          .height('100%')
        }
        .width('100%')
        .height('100%')
      } else {
        Column() {
          Column() {
            this.activeView()
          }
          .layoutWeight(1)
          .width('100%')

          Row() {
            this.bottomTab(0, '纪要', $r('app.media.ic_doc'))
            this.bottomTab(1, '工作台', $r('app.media.ic_wave'))
            this.bottomTab(2, '设置', $r('app.media.ic_settings'))
          }
          .width('100%')
          .height(56)
          .backgroundColor($r('app.color.tab_bar'))
          .backdropBlur(20)
          .border({ width: { top: 0.5 }, color: $r('app.color.border_hairline') })

          Row() {
            Row()
              .width(134)
              .height(5)
              .borderRadius(3)
              .backgroundColor($r('app.color.fill_strong'))
          }
          .width('100%')
          .height(14)
          .justifyContent(FlexAlign.Center)
          .backgroundColor($r('app.color.tab_bar'))
          .onClick(() => this.store.openIntent())
        }
        .width('100%')
        .height('100%')
      }

      if (this.store.processing) {
        this.processingOverlay()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.bg_canvas'))
    .onAreaChange((oldArea: Area, newArea: Area) => {
      this.store.updateWindow(Number(newArea.width));
    })
    .bindSheet(this.rootSheetVisible(), this.rootSheet(), {
      height: this.rootSheetHeight(),
      dragBar: true,
      showClose: false,
      preferType: SheetType.BOTTOM,
      backgroundColor: this.store.initialized && !this.store.settings.privacyAccepted
        ? $r('app.color.bg_elevated') : $r('app.color.bg_canvas'),
      onDisappear: () => {
        if (this.store.sheet !== 'none') this.store.sheet = 'none';
      }
    })
  }
}
