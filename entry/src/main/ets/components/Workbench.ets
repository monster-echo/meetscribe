import { AppConstants } from '../common/Constants';
import { Formatters } from '../common/Formatters';
import { Layout } from '../common/Layout';
import { ActionItem, DocBlock, DocTemplateId, ExtractedEntity, MeetingRecord, TranscriptSegment } from '../common/Types';
import { AppStore } from '../services/AppStore';
import { CircleIconButton, EmptyState, EntityText, HdsSegment, LockBadge } from './CommonUi';

@ComponentV2
export struct WorkbenchView {
  @Param store: AppStore = AppStore.getInstance();

  private wide(): boolean {
    return Layout.isWide(this.store.currentBreakpoint);
  }

  @Builder
  header() {
    Row({ space: 8 }) {
      Column({ space: 2 }) {
        Row({ space: 6 }) {
          Text(this.store.activeMeeting ? this.store.activeMeeting.title : '工作台')
            .fontSize(17)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          LockBadge({ processing: this.store.processing, onTap: () => this.store.openSecuritySheet() })
        }
        if (this.store.activeMeeting) {
          Text(this.store.activeMeeting.hasDocument ? '已成稿 · 端侧生成' : '端侧转写 · 数据不出设备')
            .fontSize(11)
            .fontColor($r('app.color.text_tertiary'))
            .maxLines(1)
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      CircleIconButton({
        icon: $r('app.media.ic_sparkle'), label: '脱敏润色', diameter: 36, iconSize: 18,
        onTap: () => this.store.openPolish()
      })
      CircleIconButton({
        icon: $r('app.media.ic_export'), label: '导出文稿', diameter: 36, iconSize: 18,
        onTap: () => this.store.openExport()
      })
    }
    .width('100%')
    .height(56)
    .padding({ left: 20, right: 16 })
    .backgroundColor($r('app.color.bg_canvas'))
  }

  @Builder
  streamPane(compact: boolean) {
    TranscriptPane({ store: this.store, compact: compact })
  }

  @Builder
  docPane() {
    DocPaper({ store: this.store })
  }

  build() {
    Column() {
      this.header()
      if (this.store.asrUnavailable.length > 0) {
        Row({ space: 6 }) {
          Image($r('app.media.ic_lock'))
            .width(13)
            .height(13)
            .fillColor($r('app.color.warning'))
          Text(this.store.asrUnavailable)
            .fontSize(11.5)
            .fontColor($r('app.color.warning'))
            .layoutWeight(1)
            .maxLines(2)
        }
        .width('100%')
        .padding({ left: 20, right: 20, bottom: 6 })
      }
      if (this.store.activeMeeting === null) {
        EmptyState({
          title: '还没有选择会议', subtitle: '从「纪要」里打开一场会议，或直接开始端侧录音',
          actionText: '开始录音', onAction: () => this.store.startRecording('')
        })
      } else if (this.wide()) {
        Row({ space: Layout.splitGap(this.store.currentBreakpoint) }) {
          Column({ space: 10 }) {
            AcousticCanvas({ store: this.store, compact: true, inset: false })
            this.streamPane(true)
          }
          .layoutWeight(46)
          .height('100%')

          Column() {
            this.docPane()
          }
          .layoutWeight(54)
          .height('100%')
        }
        .width('100%')
        .layoutWeight(1)
        .padding({ left: 20, right: 20, bottom: 16 })
      } else {
        AcousticCanvas({ store: this.store, compact: false })
        Row() {
          HdsSegment({
            labels: ['转写流', '公文成稿'], selected: this.store.workbenchMode === 'stream' ? 0 : 1,
            onSelect: (index: number) => this.store.setWorkbenchMode(index === 0 ? 'stream' : 'doc')
          })
        }
        .width('100%')
        .padding({ left: 20, right: 20, top: 10, bottom: 6 })

        Column() {
          if (this.store.workbenchMode === 'stream') {
            this.streamPane(false)
          } else {
            this.docPane()
          }
        }
        .width('100%')
        .layoutWeight(1)
        .padding({ left: 20, right: 20, bottom: 8 })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.bg_canvas'))
  }
}

@ComponentV2
export struct AcousticCanvas {
  @Param store: AppStore = AppStore.getInstance();
  @Param compact: boolean = false;
  @Param inset: boolean = true;
  @Local phase: number = 0;
  private timer: number = -1;

  aboutToAppear(): void {
    this.timer = setInterval(() => {
      this.phase = (this.phase + 1) % 10000;
    }, 260);
  }

  aboutToDisappear(): void {
    if (this.timer >= 0) clearInterval(this.timer);
  }

  private activeMeeting(): MeetingRecord | null {
    return this.store.activeMeeting;
  }

  private statusLabel(): string {
    if (this.store.recordingState === 'recording') return '录制中';
    if (this.store.recordingState === 'paused') return '已暂停';
    if (this.store.recordingState === 'processing') return '整理中';
    if (this.store.isPlaying) return '回听中';
    return this.store.activeMeeting && this.store.activeMeeting.hasDocument ? '已成稿' : '待整理';
  }

  private progressIndex(): number {
    const meeting: MeetingRecord | null = this.activeMeeting();
    if (!meeting) return 0;
    if (this.store.recordingState === 'recording' || this.store.recordingState === 'paused') {
      if (this.store.segments.length > 0) {
        return this.store.segments[this.store.segments.length - 1].barIndex;
      }
      return 0;
    }
    if (meeting.durationMs > 0 && this.store.playerPositionMs > 0) {
      return Math.min(AppConstants.WAVE_BARS - 1,
        Math.round(this.store.playerPositionMs / meeting.durationMs * AppConstants.WAVE_BARS));
    }
    for (let i = 0; i < this.store.segments.length; i++) {
      if (this.store.segments[i].id === this.store.activeSegmentId) return this.store.segments[i].barIndex;
    }
    return 0;
  }

  private isMarked(index: number): boolean {
    for (let i = 0; i < this.store.segments.length; i++) {
      if (this.store.segments[i].barIndex === index && this.store.segments[i].markType === 'important') return true;
    }
    return false;
  }

  private barHeight(index: number): number {
    const base: number = 8 + Math.abs(Math.sin((index + 1) * 1.63)) * (this.compact ? 20 : 28);
    if (this.store.recordingState === 'recording' && index >= this.progressIndex() - 5) {
      return base + Math.sin(this.phase / 2 + index) * 3;
    }
    return base;
  }

  private barColor(index: number): ResourceColor {
    if (this.isMarked(index)) return $r('app.color.record_red');
    if (index <= this.progressIndex()) return $r('app.color.brand_primary');
    return $r('app.color.fill_strong');
  }

  private durationText(): string {
    if (this.store.recordingState === 'recording' || this.store.recordingState === 'paused') {
      return Formatters.formatHMS(this.store.elapsedMs);
    }
    const meeting: MeetingRecord | null = this.activeMeeting();
    return Formatters.formatHMS(meeting ? meeting.durationMs : 0);
  }

  private mainIcon(): Resource {
    if (this.store.recordingState === 'recording') return $r('app.media.ic_pause');
    if (this.store.recordingState === 'paused') return $r('app.media.ic_play');
    if (this.store.isPlaying) return $r('app.media.ic_pause');
    return $r('app.media.ic_play');
  }

  private mainTap(): void {
    if (this.store.recordingState === 'recording') {
      this.store.pauseRecording();
    } else if (this.store.recordingState === 'paused') {
      this.store.resumeRecording();
    } else {
      this.store.togglePlayback();
    }
  }

  private onWaveClick(index: number): void {
    const meeting: MeetingRecord | null = this.activeMeeting();
    if (!meeting) return;
    let nearest: TranscriptSegment | null = null;
    for (let i = 0; i < this.store.segments.length; i++) {
      const s: TranscriptSegment = this.store.segments[i];
      if (!nearest || Math.abs(s.barIndex - index) < Math.abs(nearest.barIndex - index)) nearest = s;
    }
    if (nearest) {
      this.store.seekToSegment(nearest.id);
    } else if (meeting.durationMs > 0) {
      this.store.seekTo(Math.round(meeting.durationMs * index / AppConstants.WAVE_BARS));
    }
  }

  build() {
    Column({ space: this.compact ? 8 : 10 }) {
      Row() {
        Row({ space: 7 }) {
          Circle({ width: 7, height: 7 })
            .fill($r('app.color.record_red'))
            .opacity(this.store.recordingState === 'recording' ? 0.35 + (this.phase % 2) * 0.55 : 1)
          Text(this.durationText())
            .fontSize(this.compact ? 17 : 22)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
            .fontFamily('HarmonyOS Sans')
            .letterSpacing(0.2)
        }
        Blank()
        Row({ space: 5 }) {
          if (this.store.recordingState === 'recording') {
            Circle({ width: 5, height: 5 }).fill($r('app.color.record_red'))
          }
          Text(this.statusLabel())
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.store.recordingState === 'recording' ? $r('app.color.record_red') : $r('app.color.text_secondary'))
        }
        .height(22)
        .padding({ left: 8, right: 8 })
        .borderRadius(11)
        .backgroundColor(this.store.recordingState === 'recording' ? $r('app.color.record_soft') : $r('app.color.fill_quaternary'))

        if (this.store.recordingState === 'idle') {
          Text(`${this.store.playbackRate.toFixed(1)}x`)
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_secondary'))
            .padding({ left: 8, right: 8 })
            .height(22)
            .borderRadius(11)
            .backgroundColor($r('app.color.fill_quaternary'))
            .margin({ left: 6 })
            .onClick(() => this.store.cycleSpeed())
        }
      }
      .width('100%')

      Row({ space: 2 }) {
        ForEach(this.heights(), (height: number, index: number) => {
          Row()
            .layoutWeight(1)
            .height(Math.max(4, this.barHeight(index)))
            .borderRadius(2)
            .backgroundColor(this.barColor(index))
            .onClick(() => this.onWaveClick(index))
        }, (height: number, index: number) => `${index}`)
      }
      .width('100%')
      .height(this.compact ? 30 : 44)
      .alignItems(VerticalAlign.Center)

      Row({ space: 10 }) {
        Button() {
          Row({ space: 4 }) {
            Image($r('app.media.ic_plus')).width(13).height(13).fillColor($r('app.color.text_secondary'))
            Text('打点').fontSize(12.5).fontColor($r('app.color.text_secondary'))
          }
        }
        .height(32)
        .padding({ left: 12, right: 12 })
        .borderRadius(16)
        .backgroundColor($r('app.color.fill_quaternary'))
        .accessibilityText('给当前发言打点')
        .onClick(() => this.store.addMark())

        Blank()

        Button({ type: ButtonType.Circle }) {
          Image(this.mainIcon())
            .width(18)
            .height(18)
            .fillColor(Color.White)
        }
        .width(this.compact ? 38 : 44)
        .height(this.compact ? 38 : 44)
        .backgroundColor(this.store.recordingState === 'recording' || this.store.recordingState === 'paused'
          ? $r('app.color.record_red') : $r('app.color.brand_primary'))
        .accessibilityText(this.store.recordingState === 'recording' ? '暂停录音' : '播放或继续录音')
        .onClick(() => this.mainTap())

        Blank()

        Button() {
          Text(this.store.recordingState === 'idle'
            ? (this.store.workbenchMode === 'stream' ? '成稿' : '转写')
            : '完成')
            .fontSize(12.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.store.recordingState === 'idle' ? $r('app.color.brand_primary') : $r('app.color.text_secondary'))
        }
        .height(32)
        .padding({ left: 14, right: 14 })
        .borderRadius(16)
        .backgroundColor(this.store.recordingState === 'idle' ? $r('app.color.brand_soft') : $r('app.color.fill_quaternary'))
        .onClick(() => {
          if (this.store.recordingState === 'idle') {
            if (this.store.workbenchMode === 'stream') this.store.setWorkbenchMode('doc');
            else this.store.setWorkbenchMode('stream');
          } else {
            this.store.finishRecording();
          }
        })
      }
      .width('100%')
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
    .borderRadius(18)
    .backgroundColor($r('app.color.bg_surface'))
    .border({ width: 0.5, color: $r('app.color.border_hairline') })
    .margin({ left: this.inset ? 20 : 0, right: this.inset ? 20 : 0, top: 2 })
  }

  private heights(): number[] {
    const list: number[] = [];
    for (let i = 0; i < AppConstants.WAVE_BARS; i++) list.push(i);
    return list;
  }
}

@ComponentV2
export struct TranscriptPane {
  @Param store: AppStore = AppStore.getInstance();
  @Param compact: boolean = false;

  private blocks(): DocBlock[] {
    return this.store.activeDocument ? this.store.activeDocument.blocks : [];
  }

  private entitiesFor(segmentId: string): ExtractedEntity[] {
    const list: ExtractedEntity[] = [];
    for (let i = 0; i < this.store.entities.length; i++) {
      if (this.store.entities[i].segmentId === segmentId) list.push(this.store.entities[i]);
    }
    return list;
  }

  private speakerLabel(seg: TranscriptSegment): string {
    for (let i = 0; i < this.store.speakers.length; i++) {
      if (this.store.speakers[i].id === seg.speakerId) return this.store.speakers[i].label;
    }
    return `发言人${seg.speakerIndex}`;
  }

  @Builder
  segmentCard(seg: TranscriptSegment) {
    Column({ space: 8 }) {
      Row() {
        Row({ space: 5 }) {
          Text(`S${seg.speakerIndex}`)
            .fontSize(10)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_secondary'))
          Text(this.speakerLabel(seg))
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_secondary'))
        }
        .height(22)
        .padding({ left: 8, right: 8 })
        .borderRadius(11)
        .backgroundColor($r('app.color.fill_quaternary'))
        .onClick(() => this.store.openSpeakerSheet(seg.speakerId))

        Blank()

        if (seg.markType === 'important') {
          Circle({ width: 5, height: 5 }).fill($r('app.color.record_red')).margin({ right: 5 })
        }
        Text(Formatters.formatMS(seg.startMs))
          .fontSize(11)
          .fontColor($r('app.color.text_tertiary'))
      }
      .width('100%')

      EntityText({
        text: seg.text, entities: this.entitiesFor(seg.id), fontSize: this.compact ? 13.5 : 14.5,
        lineHeight: this.compact ? 22 : 23
      })
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 10, bottom: 12 })
    .borderRadius(12)
    .backgroundColor(this.store.activeSegmentId === seg.id ? $r('app.color.brand_faint') : $r('app.color.bg_surface'))
    .border({
      width: { left: this.store.activeSegmentId === seg.id ? 2.5 : 0.5, top: 0.5, right: 0.5, bottom: 0.5 },
      color: this.store.activeSegmentId === seg.id ? $r('app.color.brand_primary') : $r('app.color.border_hairline')
    })
    .onClick(() => this.store.seekToSegment(seg.id))
    .gesture(
      LongPressGesture({ repeat: false, duration: 500 })
        .onAction(() => this.store.beginSegmentEdit(seg.id, seg.text))
    )
  }

  build() {
    if (this.store.segments.length === 0) {
      Column() {
        if (this.store.livePartial.length > 0) {
          Text(this.store.livePartial)
            .fontSize(14.5)
            .lineHeight(23)
            .fontColor($r('app.color.text_secondary'))
            .padding(14)
        } else {
          EmptyState({
            title: this.store.recordingState === 'recording' ? '正在聆听…' : '还没有转写内容',
            subtitle: this.store.recordingState === 'recording'
              ? '离线语音引擎会逐句输出，敏感内容不出设备'
              : '可以回听音频，或重新生成纪要以补充内容'
          })
        }
      }
      .width('100%')
      .layoutWeight(1)
    } else {
      List({ space: 8 }) {
        ForEach(this.store.segments, (seg: TranscriptSegment) => {
          ListItem() {
            this.segmentCard(seg)
          }
        }, (seg: TranscriptSegment) => seg.id)

        if (this.store.livePartial.length > 0) {
          ListItem() {
            Row({ space: 6 }) {
              Circle({ width: 5, height: 5 }).fill($r('app.color.record_red'))
              Text(this.store.livePartial)
                .fontSize(13.5)
                .lineHeight(21)
                .fontColor($r('app.color.text_tertiary'))
                .layoutWeight(1)
            }
            .width('100%')
            .padding(12)
            .borderRadius(12)
            .backgroundColor($r('app.color.fill_quaternary'))
          }
        }
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .padding({ top: 4, bottom: 12 })
    }
  }
}

@ComponentV2
export struct DocPaper {
  @Param store: AppStore = AppStore.getInstance();

  private quickTemplates(): string[] {
    return ['minutes', 'notice', 'outline'];
  }

  private templateLabel(id: string): string {
    return AppConstants.templateMeta(id).shortName;
  }

  private todoOf(id: string): ActionItem | null {
    for (let i = 0; i < this.store.todos.length; i++) {
      if (this.store.todos[i].id === id) return this.store.todos[i];
    }
    return null;
  }

  private todoDone(id: string): boolean {
    const item: ActionItem | null = this.todoOf(id);
    return item !== null && item.completed;
  }

  private refLabel(ms: number): string {
    return Formatters.formatMS(ms);
  }

  @Builder
  templateChips() {
    Row({ space: 6 }) {
      ForEach(this.quickTemplates(), (id: string) => {
        Text(this.templateLabel(id))
          .fontSize(12)
          .fontWeight(this.store.activeDocument && this.store.activeDocument.templateId === id
            ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(this.store.activeDocument && this.store.activeDocument.templateId === id
            ? $r('app.color.brand_primary') : $r('app.color.text_secondary'))
          .padding({ left: 10, right: 10 })
          .height(28)
          .borderRadius(8)
          .backgroundColor(this.store.activeDocument && this.store.activeDocument.templateId === id
            ? $r('app.color.brand_soft') : Color.Transparent)
          .onClick(() => this.store.openDocument(id as DocTemplateId))
      }, (id: string) => id)
      Text('更多')
        .fontSize(12)
        .fontColor($r('app.color.text_tertiary'))
        .padding({ left: 8, right: 6 })
        .onClick(() => this.store.openTemplateSheet())
      Blank()
      Text('脱敏润色')
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.brand_primary'))
        .onClick(() => this.store.openPolish())
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 10, bottom: 6 })
  }

  @Builder
  blockView(block: DocBlock) {
    if (block.kind === 'title') {
      Text(block.text)
        .width('100%')
        .fontSize(21)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_primary'))
        .textAlign(TextAlign.Center)
        .lineHeight(30)
        .margin({ top: 6, bottom: 4 })
        .onClick(() => this.store.beginBlockEdit(block.id, block.text, 'title'))
    } else if (block.kind === 'code') {
      Text(block.text)
        .width('100%')
        .fontSize(12)
        .fontColor($r('app.color.text_secondary'))
        .textAlign(TextAlign.End)
        .fontFamily('HarmonyOS Sans')
        .margin({ bottom: 4 })
        .onClick(() => this.store.beginBlockEdit(block.id, block.text, 'block'))
    } else if (block.kind === 'redRule') {
      Row()
        .width('100%')
        .height(1.2)
        .backgroundColor($r('app.color.doc_rule_red'))
        .margin({ top: 2, bottom: 12 })
    } else if (block.kind === 'divider') {
      Row()
        .width('100%')
        .height(0.5)
        .backgroundColor($r('app.color.border_hairline'))
        .margin({ top: 8, bottom: 8 })
    } else if (block.kind === 'meta') {
      Text(block.text)
        .width('100%')
        .fontSize(12)
        .lineHeight(20)
        .fontColor($r('app.color.text_secondary'))
        .margin({ bottom: 2 })
        .onClick(() => this.store.beginBlockEdit(block.id, block.text, 'block'))
    } else if (block.kind === 'heading') {
      Text(block.text)
        .width('100%')
        .fontSize(15)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_primary'))
        .lineHeight(24)
        .margin({ top: 14, bottom: 4 })
        .onClick(() => this.store.beginBlockEdit(block.id, block.text, 'block'))
    } else if (block.kind === 'bullet') {
      Row({ space: 6 }) {
        Text('•').fontSize(14).fontColor($r('app.color.text_secondary'))
        EntityText({
          text: block.text, entities: this.entitiesFor(block.refSegmentId), fontSize: 14.5, lineHeight: 25
        })
          .layoutWeight(1)
      }
      .width('100%')
      .margin({ bottom: 2 })
      .alignItems(VerticalAlign.Top)
      .onClick(() => this.store.beginBlockEdit(block.id, block.text, 'block'))
    } else if (block.kind === 'todo') {
      Row({ space: 8 }) {
        Row({ space: 8 }) {
          Stack() {
            Row()
              .width(17)
              .height(17)
              .borderRadius(5)
              .border({ width: 1.2, color: this.todoDone(block.todoId)
                ? $r('app.color.brand_primary') : $r('app.color.text_tertiary') })
              .backgroundColor(this.todoDone(block.todoId)
                ? $r('app.color.brand_primary') : Color.Transparent)
            if (this.todoDone(block.todoId)) {
              Image($r('app.media.ic_check')).width(11).height(11).fillColor(Color.White)
            }
          }
          .width(20)
          .height(20)

          Text(block.text)
            .fontSize(13.5)
            .lineHeight(22)
            .fontColor(this.todoDone(block.todoId)
              ? $r('app.color.text_tertiary') : $r('app.color.text_primary'))
            .decoration({
              type: this.todoDone(block.todoId)
                ? TextDecorationType.LineThrough : TextDecorationType.None,
              color: $r('app.color.text_tertiary')
            })
            .layoutWeight(1)
        }
        .layoutWeight(1)
        .onClick(() => this.store.toggleTodo(block.todoId))

        Image($r('app.media.ic_calendar'))
          .width(17)
          .height(17)
          .fillColor($r('app.color.text_tertiary'))
          .onClick(() => this.store.addTodoToCalendar(block.todoId))
      }
      .width('100%')
      .padding({ top: 5, bottom: 5 })
    } else if (block.kind === 'signoff') {
      Text(block.text)
        .width('100%')
        .fontSize(13)
        .lineHeight(22)
        .fontColor($r('app.color.text_secondary'))
        .textAlign(TextAlign.End)
        .margin({ top: 18 })
        .onClick(() => this.store.beginBlockEdit(block.id, block.text, 'block'))
    } else {
      Column({ space: 3 }) {
        Column() {
          EntityText({
            text: block.text, entities: this.entitiesFor(block.refSegmentId), fontSize: 14.5, lineHeight: 26,
            indent: true
          })
        }
        .width('100%')
        .onClick(() => this.store.beginBlockEdit(block.id, block.text, 'block'))

        if (block.refSegmentId.length > 0) {
          Row() {
            Blank()
            Text(`[${this.refLabel(block.refTimeMs)}]`)
              .fontSize(10.5)
              .fontColor($r('app.color.brand_primary'))
              .padding({ left: 5, right: 5, top: 1, bottom: 1 })
              .borderRadius(4)
              .backgroundColor($r('app.color.brand_faint'))
              .onClick(() => this.store.seekToSegment(block.refSegmentId))
          }
          .width('100%')
        }
      }
      .width('100%')
      .margin({ bottom: 6 })
    }
  }

  private blocks(): DocBlock[] {
    return this.store.activeDocument ? this.store.activeDocument.blocks : [];
  }

  private entitiesFor(segmentId: string): ExtractedEntity[] {
    const list: ExtractedEntity[] = [];
    if (segmentId.length === 0) return list;
    for (let i = 0; i < this.store.entities.length; i++) {
      if (this.store.entities[i].segmentId === segmentId) list.push(this.store.entities[i]);
    }
    return list;
  }

  @Builder
  paperBody() {
    Column({ space: 0 }) {
      if (this.store.activeDocument) {
        ForEach(this.blocks(), (block: DocBlock) => {
          this.blockView(block)
        }, (block: DocBlock) => block.id)
      } else if (this.store.recordingState !== 'idle') {
        Column({ space: 10 }) {
          Text('正在记录')
            .fontSize(17)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
          Text('本次会议结束后，会在本机按党政公文版式自动生成纪要，不上传任何内容。')
            .fontSize(13.5)
            .lineHeight(22)
            .fontColor($r('app.color.text_secondary'))
        }
        .width('100%')
        .padding({ top: 24 })
        .alignItems(HorizontalAlign.Start)
      } else {
        EmptyState({
          title: '还没有生成文稿',
          subtitle: '基于转写内容，本机套用会议纪要模板，可继续编辑与导出',
          actionText: '生成会议纪要',
          onAction: () => this.store.openDocument('minutes')
        })
      }
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 14, bottom: 24 })
    .alignItems(HorizontalAlign.Start)
  }

  build() {
    Column() {
      Row() {
        this.templateChips()
      }
      .width('100%')
      .backgroundColor($r('app.color.bg_surface'))
      .borderRadius({ topLeft: 16, topRight: 16 })
      .border({ width: 0.5, color: $r('app.color.border_hairline') })

      Scroll() {
        Column() {
          this.paperBody()
        }
        .width('100%')
        .backgroundColor($r('app.color.bg_paper'))
        .borderRadius({ bottomLeft: 16, bottomRight: 16 })
        .border({
          width: { left: 0.5, right: 0.5, bottom: 0.5 },
          color: $r('app.color.border_hairline')
        })
      }
      .align(Alignment.Top)
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
    }
    .width('100%')
    .height('100%')
  }
}
