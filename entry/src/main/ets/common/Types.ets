/**
 * MeetScribe 领域模型。
 *
 * 所有可持久化结构都保持「纯数据」：Store 写库后重新读取并整体替换数组，
 * 以避免 ArkTS 对深层对象变更的观察盲区。
 */

export type Breakpoint = 'sm' | 'md' | 'lg' | 'xl';
export type ThemeMode = 'light' | 'dark' | 'system';
export type MeetingStatus = 'recording' | 'processing' | 'ready' | 'interrupted';
export type MeetingCategory = 'gov' | 'biz';
export type SecurityLevel = 'normal' | 'confidential';
export type WorkbenchMode = 'stream' | 'doc';
export type RecordingState = 'idle' | 'recording' | 'paused' | 'processing';
export type FilterKind = 'all' | 'meeting' | 'doc';
export type ProTier = 'free' | 'monthly' | 'yearly';
export type SegmentMark = 'none' | 'important' | 'todo' | 'question';
export type EntityType = 'person' | 'org' | 'date' | 'money' | 'location' | 'phone';
export type DocBlockKind = 'title' | 'code' | 'redRule' | 'meta' | 'heading' | 'paragraph' | 'bullet' | 'todo' | 'signoff' | 'divider';
export type DocTemplateId = 'minutes' | 'notice' | 'outline' | 'visit' | 'record' | 'weekly' | 'report';

export type SheetKind =
  | 'none'
  | 'security'
  | 'polish'
  | 'export'
  | 'import'
  | 'speaker'
  | 'speakerMerge'
  | 'membership'
  | 'permissions'
  | 'legal'
  | 'feedback'
  | 'network'
  | 'templates'
  | 'hotwords'
  | 'meetingActions'
  | 'intent'
  | 'blockEdit'
  | 'segmentEdit';

export type DialogKind = 'none' | 'consent' | 'wipe' | 'recovery' | 'permissionDenied' | 'deleteMeeting';

export interface MeetingRecord {
  id: string;
  title: string;
  category: MeetingCategory;
  status: MeetingStatus;
  securityLevel: SecurityLevel;
  createdAt: number;
  updatedAt: number;
  durationMs: number;
  speakerCount: number;
  tags: string[];
  hasDocument: boolean;
  docCode: string;
  location: string;
  host: string;
  attendees: string;
  templateId: DocTemplateId;
  polished: boolean;
  audioChunks: number;
  audioEncrypted: boolean;
  isDemo: boolean;
}

export interface TranscriptSegment {
  id: string;
  meetingId: string;
  speakerId: string;
  speakerIndex: number;
  startMs: number;
  endMs: number;
  text: string;
  isEdited: boolean;
  markType: SegmentMark;
  barIndex: number;
}

export interface SpeakerProfile {
  id: string;
  meetingId: string;
  label: string;
  colorIndex: number;
  speakerIndex: number;
}

export interface ExtractedEntity {
  id: string;
  meetingId: string;
  segmentId: string;
  type: EntityType;
  value: string;
  placeholder: string;
}

export interface ActionItem {
  id: string;
  meetingId: string;
  segmentId: string;
  assignee: string;
  content: string;
  dueDateText: string;
  completed: boolean;
  calendarEventId: string;
}

export interface DocBlock {
  id: string;
  kind: DocBlockKind;
  text: string;
  refSegmentId: string;
  refTimeMs: number;
  todoId: string;
}

export interface GeneratedDocument {
  id: string;
  meetingId: string;
  templateId: DocTemplateId;
  title: string;
  blocks: DocBlock[];
  plainText: string;
  version: number;
  source: string;
  updatedAt: number;
}

export interface DocTemplateMeta {
  id: DocTemplateId;
  name: string;
  shortName: string;
  category: string;
  proOnly: boolean;
  description: string;
}

export interface NetworkAuditLog {
  id: string;
  timestamp: number;
  purpose: string;
  payloadBytes: number;
  desensitizedCount: number;
  result: string;
  note: string;
}

export interface AppSettings {
  themeMode: ThemeMode;
  liveViewEnabled: boolean;
  strictOffline: boolean;
  privacyAccepted: boolean;
  onboardingSeen: boolean;
  proTier: ProTier;
  proExpireAt: number;
  hotWords: string[];
  quotaMonthKey: string;
  usedMinutes: number;
  demoSeeded: boolean;
  lastBackupAt: number;
}

export interface AudioManifest {
  meetingId: string;
  title: string;
  startedAt: number;
  durationMs: number;
  chunkMs: number;
  sampleRate: number;
  channels: number;
  bitDepth: number;
  encrypted: boolean;
  chunkCount: number;
  status: MeetingStatus;
}

export interface RecordingSnapshot {
  meetingId: string;
  title: string;
  startedAt: number;
  durationMs: number;
  chunkCount: number;
  encrypted: boolean;
}

export interface PolishChange {
  kind: string;
  before: string;
  after: string;
}

export interface PolishPreview {
  maskedText: string;
  restoredText: string;
  changes: PolishChange[];
  maskedCount: number;
  blockTexts: string[];
  mappingJson: string;
}

export interface IapPlan {
  productId: string;
  tier: ProTier;
  title: string;
  period: string;
  priceText: string;
  originalPriceText: string;
  badge: string;
  description: string;
}

export interface IapResult {
  success: boolean;
  tier: ProTier;
  expireAt: number;
  message: string;
}

export interface IapCatalog {
  items: IapPlan[];
  fromStore: boolean;
}

export interface CardSnapshot {
  hasRecent: boolean;
  recentTitle: string;
  recentMeta: string;
  isRecording: boolean;
  elapsedText: string;
  latestLine: string;
  todoText: string;
}

export interface LaunchAction {
  action: string;
  meetingId: string;
  query: string;
  autoStart: boolean;
}

export interface PermissionRow {
  name: string;
  purpose: string;
  state: string;
  required: boolean;
}

export interface CalendarResult {
  success: boolean;
  message: string;
}

export interface SpeakerOption {
  id: string;
  label: string;
  speakerIndex: number;
}
