import { abilityAccessCtrl, common, Permissions } from '@kit.AbilityKit';
import { formBindingData, formInfo, formProvider } from '@kit.FormKit';
import { promptAction } from '@kit.ArkUI';
import { fileIo as fs } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { AppConstants } from '../common/Constants';
import { Formatters } from '../common/Formatters';
import { Layout } from '../common/Layout';
import { ThemeManager } from '../common/ThemeManager';
import {
  ActionItem,
  AppSettings,
  Breakpoint,
  CalendarResult,
  CardSnapshot,
  DialogKind,
  DocBlock,
  DocTemplateId,
  ExtractedEntity,
  FilterKind,
  GeneratedDocument,
  IapCatalog,
  IapPlan,
  IapResult,
  LaunchAction,
  MeetingRecord,
  NetworkAuditLog,
  PermissionRow,
  PolishPreview,
  RecordingSnapshot,
  RecordingState,
  SegmentMark,
  SheetKind,
  SpeakerProfile,
  ThemeMode,
  TranscriptSegment,
  WorkbenchMode
} from '../common/Types';
import { AudioVault } from './AudioVault';
import { BackupService } from './BackupService';
import { CalendarService } from './CalendarService';
import { DemoData, DemoSeed } from './DemoData';
import { AnalysisResult, LocalPolisher, TextAnalyzer, TemplateEngine } from './Engine';
import { ExportFormat, ExportResult, ExportService } from './ExportService';
import { IapService } from './IapService';
import { MeetingDatabase } from './MeetingDatabase';
import { PlaybackService } from './PlaybackService';
import { RecordingCallbacks, RecordingService, RecordingStopResult } from './RecordingService';

/**
 * 应用唯一状态源。
 *
 * 页面只读取 @Trace 字段，写入统一走 Store 方法；数据库写完后重新读取并整体替换数组，
 * 这样既能保证 ArkTS V2 的观察，也能让「崩溃恢复」「重启后一致」有唯一事实来源。
 */
@ObservedV2
export class AppStore {
  private static instance: AppStore | null = null;

  static getInstance(): AppStore {
    if (!AppStore.instance) AppStore.instance = new AppStore();
    return AppStore.instance;
  }

  private db: MeetingDatabase = new MeetingDatabase();
  private context: common.UIAbilityContext | null = null;
  private recorder: RecordingService = new RecordingService();
  private playback: PlaybackService = new PlaybackService();
  private searchTimer: number = -1;
  private recordingMeetingId: string = '';


  @Trace initialized: boolean = false;
  @Trace settings: AppSettings = MeetingDatabase.defaultSettings();
  @Trace meetings: MeetingRecord[] = [];
  @Trace activeMeeting: MeetingRecord | null = null;
  @Trace segments: TranscriptSegment[] = [];
  @Trace speakers: SpeakerProfile[] = [];
  @Trace todos: ActionItem[] = [];
  @Trace entities: ExtractedEntity[] = [];
  @Trace documents: GeneratedDocument[] = [];
  @Trace activeDocument: GeneratedDocument | null = null;
  @Trace activeTab: number = 0;
  @Trace workbenchMode: WorkbenchMode = 'stream';
  @Trace recordingState: RecordingState = 'idle';
  @Trace elapsedMs: number = 0;
  @Trace livePartial: string = '';
  @Trace activeSegmentId: string = '';
  @Trace searchQuery: string = '';
  @Trace filter: FilterKind = 'all';
  @Trace sheet: SheetKind = 'none';
  @Trace dialog: DialogKind = 'none';
  @Trace showOnboarding: boolean = false;
  @Trace processing: boolean = false;
  @Trace currentBreakpoint: Breakpoint = 'sm';
  @Trace windowWidthVp: number = 360;
  @Trace audioReady: boolean = false;
  @Trace playerPositionMs: number = 0;
  @Trace isPlaying: boolean = false;
  @Trace playbackRate: number = 1;
  @Trace asrUnavailable: string = '';
  @Trace pendingRecovery: RecordingSnapshot | null = null;
  @Trace pendingDeleteId: string = '';
  @Trace meetingActionId: string = '';
  @Trace speakerEditingLabel: string = '';
  @Trace selectedPlanIndex: number = 0;
  @Trace iapPlans: IapPlan[] = AppConstants.IAP_PLANS.slice();
  @Trace iapFromStore: boolean = false;
  @Trace buying: boolean = false;
  @Trace auditLogs: NetworkAuditLog[] = [];
  @Trace legalTitle: string = '';
  @Trace legalMarkdown: string = '';
  @Trace polishPreview: PolishPreview | null = null;
  @Trace permissionRows: PermissionRow[] = [];
  @Trace pendingLaunch: LaunchAction | null = null;
  @Trace toastText: string = '';
  @Trace exportBusy: boolean = false;
  @Trace editingId: string = '';
  @Trace editingText: string = '';
  @Trace editingKind: string = '';
  @Trace activeSpeakerId: string = '';
  @Trace mergeSourceSpeakerId: string = '';

  get isPro(): boolean {
    if (this.settings.proTier === 'free') return false;
    return this.settings.proExpireAt === 0 || this.settings.proExpireAt > Date.now();
  }

  get proLabel(): string {
    if (!this.isPro) return '免费版';
    return this.settings.proTier === 'yearly' ? '密记 Pro · 年度' : '密记 Pro · 月度';
  }

  get effectiveDark(): boolean {
    return this.settings.themeMode === 'dark';
  }

  async init(context: common.UIAbilityContext): Promise<void> {
    this.context = context;
    await this.db.init(context);
    this.settings = await this.db.loadSettings();
    if (this.settings.proTier !== 'free' && this.settings.proExpireAt > 0
      && this.settings.proExpireAt < Date.now()) {
      this.settings.proTier = 'free';
      this.settings.proExpireAt = 0;
      await this.persistSettings();
    }
    ThemeManager.applyMode(this.settings.themeMode);
    this.playback.setCallbacks({
      onTime: (positionMs: number) => {
        this.playerPositionMs = positionMs;
        this.syncActiveByPosition();
      },
      onState: (playing: boolean) => {
        this.isPlaying = playing;
      },
      onDuration: (durationMs: number) => {
      },
      onError: (message: string) => {
        promptAction.showToast({ message: message });
      }
    });
    this.initialized = true;
    if (this.settings.privacyAccepted) {
      await this.bootstrap();
    }
  }

  private async bootstrap(): Promise<void> {
    await this.refreshMeetings();
    if (this.meetings.length === 0 && !this.settings.demoSeeded) {
      await this.seedDemo();
    }
    if (!this.settings.onboardingSeen) {
      this.showOnboarding = true;
    }
    await this.refreshAudit();
    if (this.context) {
      const pending: RecordingSnapshot[] = AudioVault.listPending(this.context);
      if (pending.length > 0) {
        this.pendingRecovery = pending[0];
        if (this.settings.onboardingSeen) this.dialog = 'recovery';
      }
    }
    if (this.meetings.length > 0 && !this.activeMeeting) {
      await this.openMeeting(this.meetings[0].id, false);
    }
    if (this.pendingLaunch && this.settings.privacyAccepted) {
      await this.executePendingLaunch();
    }
  }

  private cloneSettings(): AppSettings {
    return {
      themeMode: this.settings.themeMode,
      liveViewEnabled: this.settings.liveViewEnabled,
      strictOffline: this.settings.strictOffline,
      privacyAccepted: this.settings.privacyAccepted,
      onboardingSeen: this.settings.onboardingSeen,
      proTier: this.settings.proTier,
      proExpireAt: this.settings.proExpireAt,
      hotWords: this.settings.hotWords.slice(),
      quotaMonthKey: this.settings.quotaMonthKey,
      usedMinutes: this.settings.usedMinutes,
      demoSeeded: this.settings.demoSeeded,
      lastBackupAt: this.settings.lastBackupAt
    };
  }

  private async persistSettings(): Promise<void> {
    this.settings = this.cloneSettings();
    await this.db.saveSettings(this.settings);
  }

  async acceptPrivacy(): Promise<void> {
    this.settings.privacyAccepted = true;
    await this.persistSettings();
    await this.bootstrap();
  }

  async completeOnboarding(): Promise<void> {
    this.showOnboarding = false;
    this.settings.onboardingSeen = true;
    await this.persistSettings();
    if (this.pendingRecovery && this.dialog === 'none') this.dialog = 'recovery';
    if (this.pendingLaunch) await this.executePendingLaunch();
  }

  updateWindow(widthVp: number): void {
    this.windowWidthVp = Math.round(widthVp);
    this.currentBreakpoint = Layout.resolve(widthVp, this.currentBreakpoint);
  }

  receiveLaunch(action: LaunchAction): void {
    this.pendingLaunch = action;
    if (this.initialized && this.settings.privacyAccepted) {
      this.executePendingLaunch().catch(() => {
      });
    }
  }

  async executePendingLaunch(): Promise<void> {
    if (!this.settings.privacyAccepted || this.showOnboarding) return;
    const action: LaunchAction | null = this.pendingLaunch;
    if (!action) return;
    this.pendingLaunch = null;
    if (action.action === 'start_record') {
      await this.startRecording('');
    } else if (action.action === 'generate_minutes') {
      this.activeTab = 1;
      await this.openDocument('minutes');
    } else if (action.action === 'search') {
      this.activeTab = 0;
      this.setSearchQuery(action.query.length > 0 ? action.query : '预算');
    } else if (action.action === 'open_meeting' && action.meetingId.length > 0) {
      await this.openMeeting(action.meetingId, true);
    }
  }

  // ---------------------------------------------------------------------------
  // Meetings / search
  // ---------------------------------------------------------------------------

  async refreshMeetings(): Promise<void> {
    let list: MeetingRecord[] = await this.db.listMeetings();
    if (this.filter === 'meeting') {
      list = list.filter((m: MeetingRecord) => m.category === 'biz');
    } else if (this.filter === 'doc') {
      list = list.filter((m: MeetingRecord) => m.category === 'gov');
    }
    const query: string = this.searchQuery.trim();
    if (query.length > 0) {
      const ids: string[] = await this.db.searchMeetingIds(query);
      list = list.filter((m: MeetingRecord) => ids.indexOf(m.id) >= 0);
    }
    this.meetings = list;
    const active: MeetingRecord | null = this.activeMeeting;
    if (active) {
      const refreshed: MeetingRecord | null = await this.db.getMeeting(active.id);
      if (refreshed) this.activeMeeting = refreshed;
    }
    await this.writeCardSnapshot();
  }

  setFilter(filter: FilterKind): void {
    this.filter = filter;
    this.refreshMeetings().catch(() => {
    });
  }

  setSearchQuery(query: string): void {
    this.searchQuery = query;
    if (this.searchTimer >= 0) clearTimeout(this.searchTimer);
    this.searchTimer = setTimeout(() => {
      this.refreshMeetings().catch(() => {
      });
    }, 220);
  }

  clearSearch(): void {
    this.searchQuery = '';
    this.refreshMeetings().catch(() => {
    });
  }

  async openMeeting(id: string, switchTab: boolean): Promise<void> {
    const meeting: MeetingRecord | null = await this.db.getMeeting(id);
    if (!meeting) return;
    await this.playback.release();
    this.audioReady = false;
    this.isPlaying = false;
    this.activeMeeting = meeting;
    await this.loadMeetingData(id);
    this.elapsedMs = meeting.durationMs;
    this.workbenchMode = this.segments.length > 0 ? 'stream' : (this.activeDocument ? 'doc' : 'stream');
    this.activeSegmentId = this.segments.length > 0 ? this.segments[0].id : '';
    this.playerPositionMs = 0;
    this.isPlaying = false;
    this.audioReady = false;
    ThemeManager.setPrivacyMode(meeting.securityLevel === 'confidential');
    if (switchTab) this.activeTab = 1;
    if (meeting.audioChunks > 0 && !meeting.isDemo) {
      this.prepareAudio().catch(() => {
      });
    }
  }

  private async loadMeetingData(id: string): Promise<void> {
    const meeting: MeetingRecord | null = this.activeMeeting;
    this.segments = await this.db.listSegments(id);
    this.speakers = await this.db.listSpeakers(id);
    this.todos = await this.db.listTodos(id);
    this.entities = await this.db.listEntities(id);
    this.documents = await this.db.listDocuments(id);
    const templateId: string = meeting ? meeting.templateId : 'minutes';
    this.activeDocument = this.pickDocument(templateId);
    if (this.segments.length === 0 && this.speakers.length === 0) {
      await this.ensureSpeakers(id, 2);
      this.speakers = await this.db.listSpeakers(id);
    }
  }

  private pickDocument(templateId: string): GeneratedDocument | null {
    for (let i = 0; i < this.documents.length; i++) {
      if (this.documents[i].templateId === templateId) return this.documents[i];
    }
    return this.documents.length > 0 ? this.documents[0] : null;
  }

  private async ensureSpeakers(meetingId: string, count: number): Promise<void> {
    for (let i = 1; i <= count; i++) {
      const sp: SpeakerProfile = {
        id: `${meetingId}_spk${i}`,
        meetingId: meetingId,
        label: `发言人${i}`,
        colorIndex: i - 1,
        speakerIndex: i
      };
      await this.db.upsertSpeaker(sp);
    }
  }

  async toggleConfidential(id: string): Promise<void> {
    const meeting: MeetingRecord | null = await this.db.getMeeting(id);
    if (!meeting) return;
    meeting.securityLevel = meeting.securityLevel === 'confidential' ? 'normal' : 'confidential';
    meeting.updatedAt = Date.now();
    await this.db.upsertMeeting(meeting);
    await this.refreshMeetings();
    if (this.activeMeeting && this.activeMeeting.id === id) {
      this.activeMeeting = meeting;
      ThemeManager.setPrivacyMode(meeting.securityLevel === 'confidential');
    }
    promptAction.showToast({ message: meeting.securityLevel === 'confidential' ? '已标记为涉密' : '已取消涉密标记' });
  }

  async deleteMeeting(id: string): Promise<void> {
    await this.db.deleteMeeting(id);
    if (this.context) AudioVault.deleteSession(this.context, id);
    if (this.activeMeeting && this.activeMeeting.id === id) {
      this.activeMeeting = null;
      this.segments = [];
      this.speakers = [];
      this.todos = [];
      this.entities = [];
      this.documents = [];
      this.activeDocument = null;
      this.audioReady = false;
      this.isPlaying = false;
      await this.playback.release();
      ThemeManager.setPrivacyMode(false);
    }
    await this.refreshMeetings();
    this.dialog = 'none';
    this.sheet = 'none';
    promptAction.showToast({ message: '已删除本地会议' });
  }

  openMeetingActions(id: string): void {
    this.meetingActionId = id;
    this.sheet = 'meetingActions';
  }

  openSecuritySheet(): void {
    this.sheet = 'security';
  }

  // ---------------------------------------------------------------------------
  // Recording
  // ---------------------------------------------------------------------------

  async startRecording(title: string): Promise<void> {
    const ctx: common.UIAbilityContext | null = this.context;
    if (!ctx) return;
    if (!this.settings.privacyAccepted) return;
    if (this.recordingState === 'recording' || this.recordingState === 'paused'
      || this.recordingState === 'processing') {
      this.activeTab = 1;
      promptAction.showToast({ message: '已有一场录音在进行中' });
      return;
    }
    const quotaKey: string = Formatters.monthKey(Date.now());
    if (this.settings.quotaMonthKey !== quotaKey) {
      this.settings.quotaMonthKey = quotaKey;
      this.settings.usedMinutes = 0;
      await this.persistSettings();
    }
    if (!this.isPro && this.settings.usedMinutes >= AppConstants.FREE_MONTHLY_MINUTES) {
      promptAction.showToast({ message: '本月免费转写额度已用完' });
      this.sheet = 'membership';
      return;
    }
    const granted: boolean = await this.requestMicrophone();
    if (!granted) {
      this.dialog = 'permissionDenied';
      return;
    }
    const now: number = Date.now();
    const meetingId: string = `m_${now}`;
    const meetingTitle: string = title.trim().length > 0 ? title.trim() : Formatters.defaultMeetingTitle(now);
    const meeting: MeetingRecord = {
      id: meetingId,
      title: meetingTitle,
      category: 'gov',
      status: 'recording',
      securityLevel: 'normal',
      createdAt: now,
      updatedAt: now,
      durationMs: 0,
      speakerCount: 2,
      tags: [],
      hasDocument: false,
      docCode: Formatters.docCode(meetingId, now),
      location: '',
      host: '',
      attendees: '',
      templateId: 'minutes',
      polished: false,
      audioChunks: 0,
      audioEncrypted: true,
      isDemo: false
    };
    await this.db.upsertMeeting(meeting);
    await this.ensureSpeakers(meetingId, 2);
    this.activeMeeting = meeting;
    this.segments = [];
    this.speakers = await this.db.listSpeakers(meetingId);
    this.todos = [];
    this.entities = [];
    this.documents = [];
    this.activeDocument = null;
    this.recordingMeetingId = meetingId;
    this.elapsedMs = 0;
    this.livePartial = '';
    this.asrUnavailable = '';
    this.activeSegmentId = '';
    this.activeTab = 1;
    this.workbenchMode = 'stream';
    this.recordingState = 'recording';
    this.processing = false;
    this.sheet = 'none';
    ThemeManager.setPrivacyMode(false);
    promptAction.showToast({ message: '录音前请依法告知与会人员' });

    const callbacks: RecordingCallbacks = {
      onPartial: (text: string) => {
        this.livePartial = text;
      },
      onFinal: (text: string, startMs: number, endMs: number, speakerIndex: number) => {
        this.handleFinalSegment(meetingId, text, startMs, endMs, speakerIndex).catch(() => {
        });
      },
      onElapsed: (elapsedMs: number) => {
        this.elapsedMs = elapsedMs;
      },
      onError: (message: string) => {
        promptAction.showToast({ message: message });
      },
      onAsrUnavailable: (message: string) => {
        this.asrUnavailable = message;
        promptAction.showToast({ message: message });
      }
    };
    const ok: boolean = await this.recorder.start(ctx, meetingId, meetingTitle,
      this.settings.hotWords, callbacks);
    if (!ok) {
      meeting.status = 'interrupted';
      await this.db.upsertMeeting(meeting);
      this.recordingState = 'idle';
      await this.refreshMeetings();
    }
    await this.writeCardSnapshot();
  }

  private async requestMicrophone(): Promise<boolean> {
    const ctx: common.UIAbilityContext | null = this.context;
    if (!ctx) return false;
    try {
      const atManager = abilityAccessCtrl.createAtManager();
      const perms: Permissions[] = ['ohos.permission.MICROPHONE'];
      const result = await atManager.requestPermissionsFromUser(ctx, perms);
      return result.authResults.length > 0 && result.authResults[0] === 0;
    } catch (_e) {
      return false;
    }
  }

  private async handleFinalSegment(meetingId: string, text: string, startMs: number, endMs: number,
    speakerIndex: number): Promise<void> {
    const cleaned: string = text.trim();
    if (cleaned.length === 0) return;
    let speaker: SpeakerProfile | null = null;
    for (let i = 0; i < this.speakers.length; i++) {
      if (this.speakers[i].speakerIndex === speakerIndex + 1) speaker = this.speakers[i];
    }
    if (!speaker) {
      const next: SpeakerProfile = {
        id: `${meetingId}_spk${speakerIndex + 1}`,
        meetingId: meetingId,
        label: `发言人${speakerIndex + 1}`,
        colorIndex: speakerIndex,
        speakerIndex: speakerIndex + 1
      };
      await this.db.upsertSpeaker(next);
      speaker = next;
    }
    const seg: TranscriptSegment = {
      id: `seg_${Date.now()}_${this.segments.length}`,
      meetingId: meetingId,
      speakerId: speaker.id,
      speakerIndex: speaker.speakerIndex,
      startMs: startMs,
      endMs: endMs,
      text: cleaned,
      isEdited: false,
      markType: 'none',
      barIndex: Math.min(AppConstants.WAVE_BARS - 1,
        Math.max(0, Math.round(startMs / Math.max(60000, this.elapsedMs) * AppConstants.WAVE_BARS)))
    };
    await this.db.insertSegment(seg);
    this.segments = await this.db.listSegments(meetingId);
    this.speakers = await this.db.listSpeakers(meetingId);
    this.activeSegmentId = seg.id;
    this.livePartial = '';
    this.elapsedMs = endMs;
    await this.writeCardSnapshot();
  }

  async pauseRecording(): Promise<void> {
    if (this.recordingState !== 'recording') return;
    await this.recorder.pause();
    this.recordingState = 'paused';
    await this.persistRecordingDuration();
    await this.writeCardSnapshot();
  }

  async resumeRecording(): Promise<void> {
    if (this.recordingState !== 'paused') return;
    await this.recorder.resume();
    this.recordingState = 'recording';
    await this.writeCardSnapshot();
  }

  async finishRecording(): Promise<void> {
    if (this.recordingState !== 'recording' && this.recordingState !== 'paused') return;
    this.recordingState = 'processing';
    this.processing = true;
    const ctx: common.UIAbilityContext | null = this.context;
    const result: RecordingStopResult = await this.recorder.stop();
    const meeting: MeetingRecord | null = this.activeMeeting;
    if (!meeting) {
      this.recordingState = 'idle';
      this.processing = false;
      return;
    }
    meeting.durationMs = result.durationMs;
    meeting.audioChunks = result.chunks;
    meeting.audioEncrypted = result.encrypted;
    meeting.updatedAt = Date.now();
    meeting.speakerCount = this.speakers.length;
    const hasText: boolean = this.segments.length > 0;
    meeting.status = hasText ? 'ready' : 'interrupted';
    await this.db.upsertMeeting(meeting);
    if (ctx) {
      await AudioVault.finalize(ctx, meeting.id, meeting.status, result.durationMs);
    }
    if (hasText) {
      await this.analyzeAndGenerate(meeting);
      this.workbenchMode = 'doc';
    } else {
      this.workbenchMode = 'stream';
    }
    this.activeMeeting = await this.db.getMeeting(meeting.id);
    await this.loadMeetingData(meeting.id);
    this.elapsedMs = result.durationMs;
    this.recordingState = 'idle';
    this.processing = false;
    this.livePartial = '';
    await this.accumulateQuota(result.durationMs);
    await this.refreshMeetings();
    await this.writeCardSnapshot();
    promptAction.showToast({ message: hasText ? '已生成规范纪要' : '音频已保存，当前无转写文本' });
    if (result.durationMs > 0 && !hasText) {
      this.prepareAudio().catch(() => {
      });
    }
  }

  private async persistRecordingDuration(): Promise<void> {
    const meeting: MeetingRecord | null = this.activeMeeting;
    if (!meeting) return;
    meeting.durationMs = this.elapsedMs;
    meeting.updatedAt = Date.now();
    await this.db.upsertMeeting(meeting);
  }

  async addMark(): Promise<void> {
    let target: TranscriptSegment | null = null;
    for (let i = 0; i < this.segments.length; i++) {
      if (this.segments[i].id === this.activeSegmentId) target = this.segments[i];
    }
    if (!target && this.segments.length > 0) target = this.segments[this.segments.length - 1];
    if (!target) {
      promptAction.showToast({ message: '还没有可打点的发言' });
      return;
    }
    const mark: SegmentMark = target.markType === 'important' ? 'none' : 'important';
    await this.db.updateSegmentMark(target.id, mark);
    if (target.meetingId) this.segments = await this.db.listSegments(target.meetingId);
    promptAction.showToast({ message: mark === 'important' ? '已打点' : '已取消打点' });
  }

  async saveSegmentText(id: string, text: string): Promise<void> {
    const clean: string = text.trim();
    if (clean.length === 0) return;
    await this.db.updateSegmentText(id, clean);
    const active: MeetingRecord | null = this.activeMeeting;
    if (active) {
      this.segments = await this.db.listSegments(active.id);
    }
  }

  private async analyzeAndGenerate(meeting: MeetingRecord): Promise<void> {
    const analyzer: TextAnalyzer = new TextAnalyzer();
    const analysis = analyzer.analyze(meeting.id, this.segments, this.speakers);
    await this.db.replaceEntities(meeting.id, analysis.entities);
    if (this.todos.length === 0) {
      await this.db.replaceTodos(meeting.id, analysis.todos);
    }
    this.entities = analysis.entities;
    this.todos = await this.db.listTodos(meeting.id);
    if (meeting.docCode.length === 0) meeting.docCode = Formatters.docCode(meeting.id, meeting.createdAt);
    const doc: GeneratedDocument = new TemplateEngine().generate(meeting, this.segments, this.speakers,
      this.todos, this.entities, 'minutes');
    await this.db.saveDocument(doc);
    meeting.hasDocument = true;
    meeting.templateId = 'minutes';
    await this.db.upsertMeeting(meeting);
    this.documents = await this.db.listDocuments(meeting.id);
    this.activeDocument = doc;
  }

  private async accumulateQuota(durationMs: number): Promise<void> {
    const key: string = Formatters.monthKey(Date.now());
    if (this.settings.quotaMonthKey !== key) {
      this.settings.quotaMonthKey = key;
      this.settings.usedMinutes = 0;
    }
    this.settings.usedMinutes += Math.ceil(durationMs / 60000);
    await this.persistSettings();
  }

  // ---------------------------------------------------------------------------
  // Speakers
  // ---------------------------------------------------------------------------

  openSpeakerSheet(id: string): void {
    this.activeSpeakerId = id;
    this.speakerEditingLabel = '';
    for (let i = 0; i < this.speakers.length; i++) {
      if (this.speakers[i].id === id) this.speakerEditingLabel = this.speakers[i].label;
    }
    this.sheet = 'speaker';
  }

  openSpeakerMerge(id: string): void {
    this.mergeSourceSpeakerId = id;
    this.sheet = 'speakerMerge';
  }

  async renameSpeaker(id: string, label: string): Promise<void> {
    const clean: string = label.trim();
    if (clean.length === 0) return;
    await this.db.renameSpeaker(id, clean);
    const active: MeetingRecord | null = this.activeMeeting;
    if (active) {
      this.speakers = await this.db.listSpeakers(active.id);
      this.segments = await this.db.listSegments(active.id);
    }
    this.sheet = 'none';
    promptAction.showToast({ message: '已全局替换发言人姓名' });
  }

  async mergeSpeaker(sourceId: string, targetId: string): Promise<void> {
    if (sourceId === targetId) return;
    await this.db.mergeSpeakers(sourceId, targetId);
    const active: MeetingRecord | null = this.activeMeeting;
    if (active) {
      this.speakers = await this.db.listSpeakers(active.id);
      this.segments = await this.db.listSegments(active.id);
      active.speakerCount = this.speakers.length;
      await this.db.upsertMeeting(active);
    }
    this.sheet = 'none';
    promptAction.showToast({ message: '已合并发言人' });
  }

  // ---------------------------------------------------------------------------
  // Documents
  // ---------------------------------------------------------------------------

  async openDocument(templateId: DocTemplateId): Promise<void> {
    const meta = AppConstants.templateMeta(templateId);
    if (meta.proOnly && !this.isPro) {
      promptAction.showToast({ message: '该模板属于密记 Pro' });
      this.sheet = 'membership';
      return;
    }
    const existing: GeneratedDocument | null = await this.db.getDocument(
      this.activeMeeting ? this.activeMeeting.id : '', templateId);
    if (existing) {
      this.activeDocument = existing;
    } else {
      await this.generateDocument(templateId);
    }
    this.workbenchMode = 'doc';
    this.sheet = 'none';
  }

  async generateDocument(templateId: DocTemplateId): Promise<void> {
    const meeting: MeetingRecord | null = this.activeMeeting;
    if (!meeting) return;
    if (this.segments.length === 0) {
      promptAction.showToast({ message: '还没有转写内容，请先录音或载入示例' });
      return;
    }
    const meta = AppConstants.templateMeta(templateId);
    if (meta.proOnly && !this.isPro) {
      this.sheet = 'membership';
      return;
    }
    const doc: GeneratedDocument = new TemplateEngine().generate(meeting, this.segments, this.speakers,
      this.todos, this.entities, templateId);
    const previous: GeneratedDocument | null = await this.db.getDocument(meeting.id, templateId);
    if (previous) doc.version = previous.version + 1;
    await this.db.saveDocument(doc);
    meeting.hasDocument = true;
    meeting.templateId = templateId;
    meeting.updatedAt = Date.now();
    await this.db.upsertMeeting(meeting);
    this.documents = await this.db.listDocuments(meeting.id);
    this.activeDocument = doc;
    this.activeMeeting = meeting;
    this.workbenchMode = 'doc';
  }

  async regenerateDocument(): Promise<void> {
    const meeting: MeetingRecord | null = this.activeMeeting;
    if (!meeting) return;
    const templateId: DocTemplateId = this.activeDocument ? this.activeDocument.templateId : 'minutes';
    await this.generateDocument(templateId);
    promptAction.showToast({ message: '已按最新转写重新生成' });
  }

  async saveBlockText(blockId: string, text: string): Promise<void> {
    const doc: GeneratedDocument | null = this.activeDocument;
    if (!doc) return;
    const blocks: DocBlock[] = [];
    let plain: string = '';
    for (let i = 0; i < doc.blocks.length; i++) {
      const b: DocBlock = doc.blocks[i];
      const next: DocBlock = {
        id: b.id, kind: b.kind, text: b.id === blockId ? text : b.text,
        refSegmentId: b.refSegmentId, refTimeMs: b.refTimeMs, todoId: b.todoId
      };
      blocks.push(next);
      plain += `${next.text}\n`;
    }
    const nextDoc: GeneratedDocument = {
      id: doc.id, meetingId: doc.meetingId, templateId: doc.templateId,
      title: doc.title, blocks: blocks, plainText: plain, version: doc.version + 1,
      source: doc.source, updatedAt: Date.now()
    };
    await this.db.saveDocument(nextDoc);
    this.activeDocument = nextDoc;
    this.documents = await this.db.listDocuments(doc.meetingId);
  }

  async saveDocumentTitle(title: string): Promise<void> {
    const doc: GeneratedDocument | null = this.activeDocument;
    if (!doc || title.trim().length === 0) return;
    const blocks: DocBlock[] = [];
    let plain: string = '';
    for (let i = 0; i < doc.blocks.length; i++) {
      const b: DocBlock = doc.blocks[i];
      const text: string = b.kind === 'title' ? title.trim() : b.text;
      blocks.push({
        id: b.id, kind: b.kind, text: text,
        refSegmentId: b.refSegmentId, refTimeMs: b.refTimeMs, todoId: b.todoId
      });
      plain += `${text}\n`;
    }
    const nextDoc: GeneratedDocument = {
      id: doc.id, meetingId: doc.meetingId, templateId: doc.templateId, title: title.trim(),
      blocks: blocks, plainText: plain, version: doc.version + 1, source: doc.source,
      updatedAt: Date.now()
    };
    await this.db.saveDocument(nextDoc);
    this.activeDocument = nextDoc;
    this.documents = await this.db.listDocuments(doc.meetingId);
  }

  async toggleTodo(id: string): Promise<void> {
    let target: ActionItem | null = null;
    for (let i = 0; i < this.todos.length; i++) {
      if (this.todos[i].id === id) target = this.todos[i];
    }
    if (!target) return;
    await this.db.setTodoCompleted(id, !target.completed);
    const active: MeetingRecord | null = this.activeMeeting;
    if (active) this.todos = await this.db.listTodos(active.id);
    await this.writeCardSnapshot();
  }

  async addTodoToCalendar(id: string): Promise<void> {
    const ctx: common.UIAbilityContext | null = this.context;
    const meeting: MeetingRecord | null = this.activeMeeting;
    if (!ctx || !meeting) return;
    let target: ActionItem | null = null;
    for (let i = 0; i < this.todos.length; i++) {
      if (this.todos[i].id === id) target = this.todos[i];
    }
    if (!target) return;
    const result: CalendarResult = await CalendarService.addTodo(ctx, target, meeting.title);
    if (result.success) {
      await this.db.setTodoCalendarId(id, result.message);
      this.todos = await this.db.listTodos(meeting.id);
    }
    promptAction.showToast({ message: result.message });
  }

  openTemplateSheet(): void {
    this.sheet = 'templates';
  }

  openPolish(): void {
    if (!this.activeDocument) {
      promptAction.showToast({ message: '请先生成纪要' });
      return;
    }
    this.polishPreview = new LocalPolisher().buildPreview(this.activeDocument.blocks, this.entities);
    this.sheet = 'polish';
  }

  async acceptPolish(): Promise<void> {
    const doc: GeneratedDocument | null = this.activeDocument;
    const preview: PolishPreview | null = this.polishPreview;
    if (!doc || !preview) return;
    const blocks: DocBlock[] = [];
    let plain: string = '';
    for (let i = 0; i < doc.blocks.length; i++) {
      const b: DocBlock = doc.blocks[i];
      const text: string = i < preview.blockTexts.length ? preview.blockTexts[i] : b.text;
      blocks.push({
        id: b.id, kind: b.kind, text: text, refSegmentId: b.refSegmentId,
        refTimeMs: b.refTimeMs, todoId: b.todoId
      });
      plain += `${text}\n`;
    }
    const next: GeneratedDocument = {
      id: doc.id, meetingId: doc.meetingId, templateId: doc.templateId, title: doc.title,
      blocks: blocks, plainText: plain, version: doc.version + 1, source: 'local_offline',
      updatedAt: Date.now()
    };
    await this.db.saveDocument(next);
    this.activeDocument = next;
    this.documents = await this.db.listDocuments(doc.meetingId);
    const active: MeetingRecord | null = this.activeMeeting;
    if (active) {
      active.polished = true;
      await this.db.upsertMeeting(active);
    }
    this.sheet = 'none';
    promptAction.showToast({ message: '已完成端侧润色并回填' });
  }

  // ---------------------------------------------------------------------------
  // Export / IAP / settings / audit
  // ---------------------------------------------------------------------------

  openExport(): void {
    if (!this.activeDocument) {
      promptAction.showToast({ message: '请先生成纪要' });
      return;
    }
    this.sheet = 'export';
  }

  async exportCurrent(format: ExportFormat): Promise<void> {
    const ctx: common.UIAbilityContext | null = this.context;
    const meeting: MeetingRecord | null = this.activeMeeting;
    const document: GeneratedDocument | null = this.activeDocument;
    if (!ctx || !meeting || !document) return;
    if (format === 'docx' && !this.isPro) {
      this.sheet = 'membership';
      promptAction.showToast({ message: '无水印 Word 公文属于密记 Pro' });
      return;
    }
    this.exportBusy = true;
    const result: ExportResult = await ExportService.export(ctx, meeting, document,
      this.todos, this.segments, this.speakers, format, !this.isPro);
    this.exportBusy = false;
    if (!result.success) {
      promptAction.showToast({ message: result.message });
      return;
    }
    await ExportService.share(ctx, result.path, format, meeting.title);
    promptAction.showToast({ message: '已生成并准备分享' });
  }

  async saveExport(format: ExportFormat): Promise<void> {
    const ctx: common.UIAbilityContext | null = this.context;
    const meeting: MeetingRecord | null = this.activeMeeting;
    const document: GeneratedDocument | null = this.activeDocument;
    if (!ctx || !meeting || !document) return;
    if (format === 'docx' && !this.isPro) {
      this.sheet = 'membership';
      return;
    }
    const result: ExportResult = await ExportService.export(ctx, meeting, document,
      this.todos, this.segments, this.speakers, format, !this.isPro);
    if (!result.success) {
      promptAction.showToast({ message: result.message });
      return;
    }
    await ExportService.saveAs(ctx, result.path, ExportService.fileName(meeting, format));
  }

  openMembership(): void {
    this.sheet = 'membership';
    const ctx: common.UIAbilityContext | null = this.context;
    if (ctx) {
      IapService.queryPlans(ctx).then((catalog: IapCatalog) => {
        this.iapPlans = catalog.items;
        this.iapFromStore = catalog.fromStore;
      });
    }
  }

  selectPlan(index: number): void {
    this.selectedPlanIndex = index;
  }

  async purchaseSelected(): Promise<void> {
    const ctx: common.UIAbilityContext | null = this.context;
    if (!ctx || this.buying) return;
    this.buying = true;
    let planIndex: number = this.selectedPlanIndex;
    if (planIndex < 0 || planIndex >= this.iapPlans.length) planIndex = 0;
    const plan: IapPlan = this.iapPlans[planIndex];
    const result: IapResult = await IapService.purchase(ctx, plan);
    this.buying = false;
    if (result.success) {
      this.settings.proTier = result.tier;
      this.settings.proExpireAt = result.expireAt;
      await this.persistSettings();
      await this.appendAudit('iap_verify', 0, 'success', result.tier);
      promptAction.showToast({ message: result.message });
      this.sheet = 'none';
    } else {
      await this.appendAudit('iap_verify', 0, 'failed', result.message);
      promptAction.showToast({ message: result.message });
    }
  }

  async restorePurchases(): Promise<void> {
    const ctx: common.UIAbilityContext | null = this.context;
    if (!ctx) return;
    const result: IapResult = await IapService.restore(ctx);
    if (result.success) {
      this.settings.proTier = result.tier;
      this.settings.proExpireAt = result.expireAt;
      await this.persistSettings();
      await this.appendAudit('iap_verify', 0, 'success', 'restore');
      promptAction.showToast({ message: result.message });
    } else {
      promptAction.showToast({ message: result.message });
    }
  }

  async setThemeMode(mode: ThemeMode): Promise<void> {
    this.settings.themeMode = mode;
    ThemeManager.applyMode(mode);
    await this.persistSettings();
  }

  async toggleLiveView(): Promise<void> {
    this.settings.liveViewEnabled = !this.settings.liveViewEnabled;
    await this.persistSettings();
  }

  async toggleStrictOffline(): Promise<void> {
    this.settings.strictOffline = !this.settings.strictOffline;
    await this.persistSettings();
    promptAction.showToast({ message: this.settings.strictOffline ? '严格离线已开启：零云端请求' : '严格离线已关闭' });
  }

  openPermissions(): void {
    this.permissionRows = [
      { name: '麦克风', purpose: '采集会议音频用于端侧转写', state: '仅使用时', required: true },
      { name: '后台运行', purpose: '锁屏或切换应用时保证录音不中断', state: '录音期间', required: true },
      { name: '日历与提醒', purpose: '把督办事项写入系统日历', state: '按需调用', required: false },
      { name: '本地文件', purpose: '导入音频、导出 Word/PDF', state: '按需调用', required: false }
    ];
    this.sheet = 'permissions';
  }

  async openNetworkPanel(): Promise<void> {
    await this.refreshAudit();
    this.sheet = 'network';
  }

  async openLegal(kind: string): Promise<void> {
    const ctx: common.UIAbilityContext | null = this.context;
    if (!ctx) return;
    let file: string = 'legal/privacy.md';
    let title: string = '隐私政策';
    if (kind === 'terms') {
      file = 'legal/terms.md';
      title = '用户协议';
    } else if (kind === 'collected') {
      file = 'legal/collected.md';
      title = '个人信息收集清单';
    } else if (kind === 'sdk') {
      file = 'legal/sdk.md';
      title = '第三方信息共享清单';
    } else if (kind === 'membership') {
      file = 'legal/membership.md';
      title = '会员服务协议';
    }
    try {
      const bytes: Uint8Array = ctx.resourceManager.getRawFileContentSync(file);
      this.legalMarkdown = util.TextDecoder.create('utf-8').decodeToString(bytes);
      this.legalTitle = title;
      this.sheet = 'legal';
    } catch (_e) {
      promptAction.showToast({ message: '协议内容暂不可用' });
    }
  }

  openFeedback(): void {
    this.sheet = 'feedback';
  }

  openHotwords(): void {
    this.sheet = 'hotwords';
  }

  openImport(): void {
    this.sheet = 'import';
  }

  openIntent(): void {
    this.sheet = 'intent';
  }

  async addHotWord(word: string): Promise<boolean> {
    const clean: string = word.trim();
    if (clean.length < 2 || clean.length > 20) return false;
    if (this.settings.hotWords.indexOf(clean) >= 0) return false;
    const limit: number = this.isPro ? AppConstants.PRO_HOTWORDS : AppConstants.FREE_HOTWORDS;
    if (this.settings.hotWords.length >= limit) return false;
    this.settings.hotWords.push(clean);
    await this.persistSettings();
    return true;
  }

  async removeHotWord(word: string): Promise<void> {
    const next: string[] = [];
    for (let i = 0; i < this.settings.hotWords.length; i++) {
      if (this.settings.hotWords[i] !== word) next.push(this.settings.hotWords[i]);
    }
    this.settings.hotWords = next;
    await this.persistSettings();
  }

  async applyHotWordPack(index: number): Promise<void> {
    if (!this.isPro) {
      this.sheet = 'membership';
      return;
    }
    const pack: string[] = AppConstants.HOTWORD_PACKS[index];
    for (let i = 0; i < pack.length; i++) {
      if (this.settings.hotWords.indexOf(pack[i]) < 0
        && this.settings.hotWords.length < AppConstants.PRO_HOTWORDS) {
        this.settings.hotWords.push(pack[i]);
      }
    }
    await this.persistSettings();
    promptAction.showToast({ message: '已加入行业热词包' });
  }

  async exportBackup(): Promise<void> {
    const ctx: common.UIAbilityContext | null = this.context;
    if (!ctx) return;
    const bundle: BackupBundle = { version: 1, createdAt: Date.now(), meetings: [], segments: [], speakers: [], todos: [], entities: [], documents: [] };
    for (let i = 0; i < this.meetings.length; i++) {
      const m: MeetingRecord = this.meetings[i];
      bundle.meetings.push(m);
      const segs: TranscriptSegment[] = await this.db.listSegments(m.id);
      const sps: SpeakerProfile[] = await this.db.listSpeakers(m.id);
      const tds: ActionItem[] = await this.db.listTodos(m.id);
      const ents: ExtractedEntity[] = await this.db.listEntities(m.id);
      const docs: GeneratedDocument[] = await this.db.listDocuments(m.id);
      for (let j = 0; j < segs.length; j++) bundle.segments.push(segs[j]);
      for (let j = 0; j < sps.length; j++) bundle.speakers.push(sps[j]);
      for (let j = 0; j < tds.length; j++) bundle.todos.push(tds[j]);
      for (let j = 0; j < ents.length; j++) bundle.entities.push(ents[j]);
      for (let j = 0; j < docs.length; j++) bundle.documents.push(docs[j]);
    }
    const path: string = await BackupService.write(ctx, JSON.stringify(bundle));
    this.settings.lastBackupAt = Date.now();
    await this.persistSettings();
    promptAction.showToast({ message: `已生成加密备份 ${Formatters.formatBytes(fs.statSync(path).size)}` });
    await ExportService.shareRaw(ctx, path, 'general.file', '密记加密备份');
  }

  confirmWipe(): void {
    this.dialog = 'wipe';
  }

  async wipeAll(): Promise<void> {
    const oldMeetings: MeetingRecord[] = this.meetings;
    const ctx: common.UIAbilityContext | null = this.context;
    await this.db.wipeAll();
    if (ctx) {
      for (let i = 0; i < oldMeetings.length; i++) {
        AudioVault.deleteSession(ctx, oldMeetings[i].id);
      }
    }
    this.settings.usedMinutes = 0;
    this.settings.demoSeeded = true;
    this.settings.lastBackupAt = 0;
    this.settings.hotWords = [];
    if (ctx) {
      AppStore.wipeExportFiles(ctx);
    }
    await this.persistSettings();
    this.meetings = [];
    this.activeMeeting = null;
    this.segments = [];
    this.speakers = [];
    this.todos = [];
    this.entities = [];
    this.documents = [];
    this.activeDocument = null;
    this.recordingState = 'idle';
    this.elapsedMs = 0;
    this.activeTab = 0;
    this.dialog = 'none';
    this.workbenchMode = 'stream';
    this.audioReady = false;
    this.isPlaying = false;
    await this.playback.release();
    ThemeManager.setPrivacyMode(false);
    await this.writeCardSnapshot();
    promptAction.showToast({ message: '已安全抹除本地数据' });
  }

  private static wipeExportFiles(ctx: common.UIAbilityContext): void {
    const dirs: string[] = [`${ctx.filesDir}/exports`];
    for (let d = 0; d < dirs.length; d++) {
      try {
        if (!fs.accessSync(dirs[d])) continue;
        const names: string[] = fs.listFileSync(dirs[d]);
        for (let i = 0; i < names.length; i++) fs.unlinkSync(`${dirs[d]}/${names[i]}`);
      } catch (_e) {
      }
    }
    try {
      const rootNames: string[] = fs.listFileSync(ctx.filesDir);
      for (let i = 0; i < rootNames.length; i++) {
        if (rootNames[i].startsWith('meetscribe_backup_') && rootNames[i].endsWith('.msbak')) {
          fs.unlinkSync(`${ctx.filesDir}/${rootNames[i]}`);
        }
      }
    } catch (_e) {
    }
  }

  async loadDemo(): Promise<void> {
    await this.seedDemo();
  }

  private async seedDemo(): Promise<void> {
    const seeds: DemoSeed[] = DemoData.build();
    for (let i = 0; i < seeds.length; i++) {
      const seed: DemoSeed = seeds[i];
      await this.db.upsertMeeting(seed.meeting);
      for (let j = 0; j < seed.speakers.length; j++) await this.db.upsertSpeaker(seed.speakers[j]);
      await this.db.replaceSegments(seed.meeting.id, seed.segments);
      await this.db.replaceTodos(seed.meeting.id, seed.todos);
      const analyzer: TextAnalyzer = new TextAnalyzer();
      const analysis: AnalysisResult = analyzer.analyze(seed.meeting.id, seed.segments, seed.speakers);
      await this.db.replaceEntities(seed.meeting.id, analysis.entities);
      const doc: GeneratedDocument = new TemplateEngine().generate(seed.meeting, seed.segments,
        seed.speakers, seed.todos, analysis.entities, seed.meeting.templateId);
      await this.db.saveDocument(doc);
      seed.meeting.hasDocument = true;
      seed.meeting.speakerCount = seed.speakers.length;
      await this.db.upsertMeeting(seed.meeting);
    }
    this.settings.demoSeeded = true;
    await this.persistSettings();
    await this.refreshMeetings();
    if (this.meetings.length > 0) await this.openMeeting(this.meetings[0].id, false);
    promptAction.showToast({ message: '已载入示例会议' });
    await this.writeCardSnapshot();
  }

  async recoverPending(): Promise<void> {
    const snapshot: RecordingSnapshot | null = this.pendingRecovery;
    this.dialog = 'none';
    if (!snapshot) return;
    const recoveredDuration: number = snapshot.durationMs > 0 ? snapshot.durationMs
      : snapshot.chunkCount * AppConstants.CHUNK_MS;
    let meeting: MeetingRecord | null = await this.db.getMeeting(snapshot.meetingId);
    if (!meeting) {
      meeting = {
        id: snapshot.meetingId,
        title: snapshot.title.length > 0 ? snapshot.title : Formatters.defaultMeetingTitle(snapshot.startedAt),
        category: 'gov', status: 'interrupted',
        securityLevel: 'normal', createdAt: snapshot.startedAt, updatedAt: Date.now(),
        durationMs: recoveredDuration, speakerCount: 2, tags: [], hasDocument: false,
        docCode: Formatters.docCode(snapshot.meetingId, snapshot.startedAt), location: '', host: '',
        attendees: '', templateId: 'minutes', polished: false, audioChunks: snapshot.chunkCount,
        audioEncrypted: snapshot.encrypted, isDemo: false
      };
    } else {
      meeting.status = 'interrupted';
      meeting.durationMs = recoveredDuration;
      meeting.audioChunks = snapshot.chunkCount;
      meeting.audioEncrypted = snapshot.encrypted;
      meeting.updatedAt = Date.now();
    }
    await this.db.upsertMeeting(meeting);
    if (this.context) await AudioVault.finalize(this.context, snapshot.meetingId, 'interrupted', recoveredDuration);
    await this.refreshMeetings();
    this.pendingRecovery = null;
    await this.openMeeting(meeting.id, true);
    promptAction.showToast({ message: '已恢复未完成录音' });
    await this.writeCardSnapshot();
  }

  async discardPending(): Promise<void> {
    const snapshot: RecordingSnapshot | null = this.pendingRecovery;
    this.dialog = 'none';
    if (!snapshot || !this.context) return;
    AudioVault.deleteSession(this.context, snapshot.meetingId);
    const meeting: MeetingRecord | null = await this.db.getMeeting(snapshot.meetingId);
    if (meeting && meeting.status === 'recording') {
      await this.db.deleteMeeting(meeting.id);
    }
    this.pendingRecovery = null;
    await this.refreshMeetings();
    promptAction.showToast({ message: '已丢弃未完成录音' });
  }

  private async prepareAudio(): Promise<void> {
    const ctx: common.UIAbilityContext | null = this.context;
    const meeting: MeetingRecord | null = this.activeMeeting;
    if (!ctx || !meeting) return;
    const wav: string = await AudioVault.ensureWav(ctx, meeting.id);
    if (wav.length === 0) {
      this.audioReady = false;
      return;
    }
    const ok: boolean = await this.playback.load(wav);
    this.audioReady = ok;
    if (ok) await this.playback.setSpeed(this.playbackRate);
  }

  async togglePlayback(): Promise<void> {
    if (!this.activeMeeting) return;
    const meeting: MeetingRecord = this.activeMeeting;
    if (!this.audioReady) {
      await this.prepareAudio();
      if (!this.audioReady) {
        promptAction.showToast({ message: meeting.isDemo ? '示例数据不含音频' : '暂无可回听音频' });
        return;
      }
    }
    await this.playback.toggle();
  }

  async seekTo(positionMs: number): Promise<void> {
    if (!this.audioReady) return;
    this.playerPositionMs = positionMs;
    await this.playback.seek(positionMs);
  }

  async seekToSegment(segmentId: string): Promise<void> {
    this.activeSegmentId = segmentId;
    for (let i = 0; i < this.segments.length; i++) {
      if (this.segments[i].id === segmentId) {
        this.playerPositionMs = this.segments[i].startMs;
        if (this.audioReady) await this.playback.seek(this.segments[i].startMs);
        return;
      }
    }
  }

  async cycleSpeed(): Promise<void> {
    const speeds: number[] = [1, 1.5, 2, 0.5];
    let index: number = speeds.indexOf(this.playbackRate);
    index = (index + 1) % speeds.length;
    this.playbackRate = speeds[index];
    await this.playback.setSpeed(this.playbackRate);
  }

  private syncActiveByPosition(): void {
    if (this.segments.length === 0) return;
    let current: TranscriptSegment = this.segments[0];
    for (let i = 0; i < this.segments.length; i++) {
      if (this.segments[i].startMs <= this.playerPositionMs) current = this.segments[i];
    }
    this.activeSegmentId = current.id;
  }

  beginBlockEdit(id: string, text: string, kind: string): void {
    this.editingId = id;
    this.editingText = text;
    this.editingKind = kind;
    this.sheet = 'blockEdit';
  }

  async saveBlockEdit(text: string): Promise<void> {
    if (this.editingKind === 'title') {
      await this.saveDocumentTitle(text);
    } else if (this.editingKind === 'segment') {
      await this.saveSegmentText(this.editingId, text);
    } else {
      await this.saveBlockText(this.editingId, text);
    }
    this.editingId = '';
    this.editingText = '';
    this.sheet = 'none';
    promptAction.showToast({ message: '已保存修改' });
  }

  beginSegmentEdit(id: string, text: string): void {
    this.editingId = id;
    this.editingText = text;
    this.editingKind = 'segment';
    this.sheet = 'segmentEdit';
  }

  setSheet(sheet: SheetKind): void {
    this.sheet = sheet;
  }

  closeSheet(): void {
    this.sheet = 'none';
  }

  setDialog(dialog: DialogKind): void {
    this.dialog = dialog;
  }

  setTab(index: number): void {
    this.activeTab = index;
    if (index !== 1) {
      ThemeManager.setPrivacyMode(false);
    } else if (this.activeMeeting && this.activeMeeting.securityLevel === 'confidential') {
      ThemeManager.setPrivacyMode(true);
    }
  }

  setWorkbenchMode(mode: WorkbenchMode): void {
    this.workbenchMode = mode;
    if (mode === 'doc' && !this.activeDocument) {
      this.openDocument('minutes').catch(() => {
      });
    }
  }

  setActiveSegment(id: string): void {
    this.activeSegmentId = id;
  }

  private async appendAudit(purpose: string, bytes: number, result: string, note: string): Promise<void> {
    const log: NetworkAuditLog = {
      id: `audit_${Date.now()}`, timestamp: Date.now(), purpose: purpose, payloadBytes: bytes,
      desensitizedCount: 0, result: result, note: note
    };
    await this.db.appendAudit(log);
    await this.refreshAudit();
  }

  private async refreshAudit(): Promise<void> {
    this.auditLogs = await this.db.listAudit(30);
  }

  private async writeCardSnapshot(): Promise<void> {
    const meeting: MeetingRecord | null = this.meetings.length > 0 ? this.meetings[0] : null;
    const todo: ActionItem | null = this.todos.length > 0 ? this.todos[0] : null;
    const snapshot: CardSnapshot = {
      hasRecent: meeting !== null,
      recentTitle: meeting ? meeting.title : '还没有会议记录',
      recentMeta: meeting ? `${Formatters.formatMeetingTime(meeting.updatedAt)} · ${Formatters.formatDuration(meeting.durationMs)}` : '点按开始第一场会议',
      isRecording: this.recordingState === 'recording',
      elapsedText: Formatters.formatHMS(this.elapsedMs),
      latestLine: this.livePartial.length > 0 ? this.livePartial
        : (this.segments.length > 0 ? this.segments[this.segments.length - 1].text : ''),
      todoText: todo ? todo.content : '暂无督办事项'
    };
    await this.db.saveCardSnapshot(JSON.stringify(snapshot));
    this.pushCardSnapshot(snapshot).catch(() => {
    });
  }

  private async pushCardSnapshot(snapshot: CardSnapshot): Promise<void> {
    try {
      const forms: formInfo.RunningFormInfo[] = await formProvider.getPublishedRunningFormInfos();
      if (!forms || forms.length === 0) return;
      const binding: formBindingData.FormBindingData = formBindingData.createFormBindingData({
        'hasRecent': snapshot.hasRecent,
        'recentTitle': snapshot.recentTitle,
        'recentMeta': snapshot.recentMeta,
        'isRecording': snapshot.isRecording,
        'elapsedText': snapshot.elapsedText,
        'latestLine': snapshot.latestLine,
        'todoText': snapshot.todoText
      });
      for (let i = 0; i < forms.length; i++) {
        await formProvider.updateForm(forms[i].formId, binding);
      }
    } catch (_e) {
      // 桌面上没有卡片或系统未授权时静默跳过
    }
  }
}

interface BackupBundle {
  version: number;
  createdAt: number;
  meetings: MeetingRecord[];
  segments: TranscriptSegment[];
  speakers: SpeakerProfile[];
  todos: ActionItem[];
  entities: ExtractedEntity[];
  documents: GeneratedDocument[];
}
