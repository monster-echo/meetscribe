import { AppStore } from '../services/AppStore';
import { Formatters } from '../common/Formatters';
import { MeetingRecord } from '../common/Types';
import { CircleIconButton, EmptyState, HdsSegment, LockBadge, SubHeader } from './CommonUi';

@ComponentV2
export struct MeetingsView {
  @Param store: AppStore = AppStore.getInstance();

  private statusText(m: MeetingRecord): string {
    if (m.status === 'recording') return '录音中';
    if (m.status === 'processing') return '整理中';
    if (m.status === 'interrupted') return '待整理';
    return m.hasDocument ? '已成稿' : '已转写';
  }

  private filterIndex(): number {
    if (this.store.filter === 'meeting') return 1;
    if (this.store.filter === 'doc') return 2;
    return 0;
  }

  @Builder
  header() {
    Row({ space: 10 }) {
      Text('纪要')
        .fontSize(26)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_primary'))
        .letterSpacing(-0.4)
      LockBadge({ processing: this.store.processing, onTap: () => this.store.openSecuritySheet() })
      if (this.store.recordingState !== 'idle' && this.store.settings.liveViewEnabled) {
        Row({ space: 6 }) {
          Circle({ width: 6, height: 6 })
            .fill($r('app.color.record_red'))
            .opacity(this.store.recordingState === 'recording' ? 0.5 : 1)
          Text(Formatters.formatMS(this.store.elapsedMs))
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .fontFamily('HarmonyOS Sans')
        }
        .height(22)
        .padding({ left: 9, right: 9 })
        .borderRadius(11)
        .backgroundColor($r('app.color.fill_quaternary'))
        .margin({ left: 2 })
        .onClick(() => this.store.setTab(1))
      }
      Blank()
      CircleIconButton({
        icon: $r('app.media.ic_import'), label: '导入音频', diameter: 36, iconSize: 18,
        onTap: () => this.store.openImport()
      })
      CircleIconButton({
        icon: $r('app.media.ic_mic'), label: '开始录音', diameter: 36, iconSize: 18, tone: 'brand',
        onTap: () => this.store.startRecording('')
      })
    }
    .width('100%')
    .height(52)
    .padding({ left: 20, right: 16 })
  }

  @Builder
  searchBar() {
    Stack({ alignContent: Alignment.Start }) {
      Row()
        .width('100%')
        .height(36)
        .borderRadius(18)
        .backgroundColor($r('app.color.fill_quaternary'))
      Row({ space: 8 }) {
        Image($r('app.media.ic_search'))
          .width(16)
          .height(16)
          .fillColor($r('app.color.text_tertiary'))
        TextInput({ text: this.store.searchQuery, placeholder: '搜索纪要、发言人' })
          .layoutWeight(1)
          .height(36)
          .padding(0)
          .fontSize(13.5)
          .fontColor($r('app.color.text_primary'))
          .placeholderColor($r('app.color.text_tertiary'))
          .backgroundColor(Color.Transparent)
          .onChange((value: string) => this.store.setSearchQuery(value))
        if (this.store.searchQuery.length > 0) {
          Button({ type: ButtonType.Circle }) {
            Image($r('app.media.ic_close'))
              .width(11)
              .height(11)
              .fillColor($r('app.color.text_tertiary'))
          }
          .width(22)
          .height(22)
          .backgroundColor($r('app.color.fill_strong'))
          .onClick(() => this.store.clearSearch())
        }
      }
      .width('100%')
      .height(36)
      .padding({ left: 12, right: 8 })
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 4 })
  }

  @Builder
  row(m: MeetingRecord, isLast: boolean) {
    Column() {
      Row({ space: 12 }) {
        Stack() {
          Image(m.category === 'gov' ? $r('app.media.ic_doc') : $r('app.media.ic_wave'))
            .width(19)
            .height(19)
            .fillColor($r('app.color.text_secondary'))
        }
        .width(32)
        .height(32)
        .borderRadius(10)
        .backgroundColor($r('app.color.fill_quaternary'))
        .alignContent(Alignment.Center)

        Column({ space: 3 }) {
          Row({ space: 6 }) {
            Text(m.title)
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
            if (m.securityLevel === 'confidential') {
              Image($r('app.media.ic_lock'))
                .width(12)
                .height(12)
                .fillColor($r('app.color.text_tertiary'))
            }
            if (m.isDemo) {
              Text('示例')
                .fontSize(9.5)
                .fontColor($r('app.color.text_tertiary'))
                .padding({ left: 4, right: 4, top: 1, bottom: 1 })
                .borderRadius(4)
                .backgroundColor($r('app.color.fill_quaternary'))
            }
          }
          .width('100%')

          Text(`${Formatters.formatMeetingTime(m.updatedAt)} · ${Formatters.formatDuration(m.durationMs)} · ${m.speakerCount}人`)
            .fontSize(12)
            .fontColor($r('app.color.text_tertiary'))
            .fontFamily('HarmonyOS Sans')
            .maxLines(1)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Row({ space: 5 }) {
          Text(this.statusText(m))
            .fontSize(11.5)
            .fontColor(m.hasDocument ? $r('app.color.text_secondary') : $r('app.color.text_tertiary'))
          Image($r('app.media.ic_chevron_right'))
            .width(16)
            .height(16)
            .fillColor($r('app.color.chevron'))
        }
      }
      .width('100%')
      .height(64)
      .padding({ left: 14, right: 12 })
      .onClick(() => this.store.openMeeting(m.id, true))
      .gesture(
        LongPressGesture({ repeat: false, duration: 480 })
          .onAction(() => this.store.openMeetingActions(m.id))
      )

      if (!isLast) {
        Row()
          .width('100%')
          .height(0.5)
          .backgroundColor($r('app.color.border_hairline'))
          .margin({ left: 58 })
      }
    }
    .width('100%')
  }

  @Builder
  list() {
    Scroll() {
      Column({ space: 0 }) {
        SubHeader({ title: '记录列表', trailing: `${this.store.meetings.length} 篇` })
        if (this.store.meetings.length === 0) {
          if (this.store.searchQuery.length > 0) {
            EmptyState({ title: '无匹配纪要', subtitle: '试试搜索「预算」「安全」或发言人姓名' })
          } else {
            EmptyState({
              title: '还没有会议记录', subtitle: '点右上角麦克风开始端侧录音，或载入示例先体验完整链路',
              actionText: '载入示例', onAction: () => this.store.loadDemo()
            })
          }
        } else {
          Column() {
            ForEach(this.store.meetings, (m: MeetingRecord, index: number) => {
              this.row(m, index === this.store.meetings.length - 1)
            }, (m: MeetingRecord) => m.id)
          }
          .width('100%')
          .borderRadius(16)
          .backgroundColor($r('app.color.bg_surface'))
          .border({ width: 0.5, color: $r('app.color.border_hairline') })
          .clip(true)
        }
      }
      .width('100%')
      .padding({ left: 20, right: 20, bottom: 24 })
    }
      .align(Alignment.Top)
    .width('100%')
    .layoutWeight(1)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }

  build() {
    Column() {
      this.header()
      this.searchBar()
      Row() {
        HdsSegment({
          labels: ['全部', '会议', '公文'],
          selected: this.filterIndex(),
          onSelect: (index: number) => {
            this.store.setFilter(index === 1 ? 'meeting' : index === 2 ? 'doc' : 'all');
          }
        })
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 12, bottom: 2 })

      this.list()
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.bg_canvas'))
  }
}
