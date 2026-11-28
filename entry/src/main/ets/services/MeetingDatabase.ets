import { common } from '@kit.AbilityKit';
import { preferences, relationalStore } from '@kit.ArkData';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppConstants } from '../common/Constants';
import {
  ActionItem,
  AppSettings,
  DocBlock,
  DocTemplateId,
  EntityType,
  ExtractedEntity,
  GeneratedDocument,
  MeetingCategory,
  MeetingRecord,
  MeetingStatus,
  NetworkAuditLog,
  SecurityLevel,
  SegmentMark,
  SpeakerProfile,
  TranscriptSegment
} from '../common/Types';

const LOG_TAG: string = 'MeetScribeDb';

/**
 * 本地加密关系库。
 *
 * StoreConfig.encrypt = true（HUKS 托管的数据库密钥），再加 S2 安全等级；
 * 文本与结构化元数据全部落在这里，音频分片另由 AudioVault 加密。
 */
export class MeetingDatabase {
  private rdb: relationalStore.RdbStore | null = null;
  private prefs: preferences.Preferences | null = null;

  static defaultSettings(): AppSettings {
    return {
      themeMode: 'system',
      liveViewEnabled: true,
      strictOffline: false,
      privacyAccepted: false,
      onboardingSeen: false,
      proTier: 'free',
      proExpireAt: 0,
      hotWords: [],
      quotaMonthKey: '',
      usedMinutes: 0,
      demoSeeded: false,
      lastBackupAt: 0
    };
  }

  async init(context: common.Context): Promise<void> {
    if (!this.prefs) {
      this.prefs = await preferences.getPreferences(context, AppConstants.PREFS_NAME);
    }
    if (!this.rdb) {
      const config: relationalStore.StoreConfig = {
        name: AppConstants.DB_NAME,
        securityLevel: relationalStore.SecurityLevel.S2,
        encrypt: true
      };
      this.rdb = await relationalStore.getRdbStore(context, config);
      await this.createTables();
    }
  }

  private async createTables(): Promise<void> {
    if (!this.rdb) return;
    await this.rdb.executeSql(
      `CREATE TABLE IF NOT EXISTS meetings (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        category TEXT NOT NULL,
        status TEXT NOT NULL,
        security_level TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        duration_ms INTEGER NOT NULL DEFAULT 0,
        speaker_count INTEGER NOT NULL DEFAULT 0,
        tags TEXT NOT NULL DEFAULT '[]',
        has_document INTEGER NOT NULL DEFAULT 0,
        doc_code TEXT NOT NULL DEFAULT '',
        location TEXT NOT NULL DEFAULT '',
        host TEXT NOT NULL DEFAULT '',
        attendees TEXT NOT NULL DEFAULT '',
        template_id TEXT NOT NULL DEFAULT 'minutes',
        polished INTEGER NOT NULL DEFAULT 0,
        audio_chunks INTEGER NOT NULL DEFAULT 0,
        audio_encrypted INTEGER NOT NULL DEFAULT 1,
        is_demo INTEGER NOT NULL DEFAULT 0
      )`
    );
    await this.rdb.executeSql(
      `CREATE TABLE IF NOT EXISTS segments (
        id TEXT PRIMARY KEY,
        meeting_id TEXT NOT NULL,
        speaker_id TEXT NOT NULL,
        speaker_index INTEGER NOT NULL DEFAULT 1,
        start_ms INTEGER NOT NULL,
        end_ms INTEGER NOT NULL,
        text TEXT NOT NULL,
        is_edited INTEGER NOT NULL DEFAULT 0,
        mark_type TEXT NOT NULL DEFAULT 'none',
        bar_index INTEGER NOT NULL DEFAULT 0
      )`
    );
    await this.rdb.executeSql(
      `CREATE TABLE IF NOT EXISTS speakers (
        id TEXT PRIMARY KEY,
        meeting_id TEXT NOT NULL,
        label TEXT NOT NULL,
        color_index INTEGER NOT NULL DEFAULT 0,
        speaker_index INTEGER NOT NULL
      )`
    );
    await this.rdb.executeSql(
      `CREATE TABLE IF NOT EXISTS todos (
        id TEXT PRIMARY KEY,
        meeting_id TEXT NOT NULL,
        segment_id TEXT NOT NULL DEFAULT '',
        assignee TEXT NOT NULL DEFAULT '',
        content TEXT NOT NULL,
        due_text TEXT NOT NULL DEFAULT '',
        completed INTEGER NOT NULL DEFAULT 0,
        calendar_event_id TEXT NOT NULL DEFAULT ''
      )`
    );
    await this.rdb.executeSql(
      `CREATE TABLE IF NOT EXISTS entities (
        id TEXT PRIMARY KEY,
        meeting_id TEXT NOT NULL,
        segment_id TEXT NOT NULL DEFAULT '',
        type TEXT NOT NULL,
        value TEXT NOT NULL,
        placeholder TEXT NOT NULL DEFAULT ''
      )`
    );
    await this.rdb.executeSql(
      `CREATE TABLE IF NOT EXISTS documents (
        id TEXT PRIMARY KEY,
        meeting_id TEXT NOT NULL,
        template_id TEXT NOT NULL,
        title TEXT NOT NULL,
        blocks_json TEXT NOT NULL DEFAULT '[]',
        plain_text TEXT NOT NULL DEFAULT '',
        version INTEGER NOT NULL DEFAULT 1,
        source TEXT NOT NULL DEFAULT 'local_offline',
        updated_at INTEGER NOT NULL
      )`
    );
    await this.rdb.executeSql(
      `CREATE TABLE IF NOT EXISTS audit_logs (
        id TEXT PRIMARY KEY,
        timestamp INTEGER NOT NULL,
        purpose TEXT NOT NULL,
        payload_bytes INTEGER NOT NULL DEFAULT 0,
        desensitized_count INTEGER NOT NULL DEFAULT 0,
        result TEXT NOT NULL DEFAULT 'success',
        note TEXT NOT NULL DEFAULT ''
      )`
    );
    await this.rdb.executeSql('CREATE INDEX IF NOT EXISTS idx_segments_meeting ON segments(meeting_id)');
    await this.rdb.executeSql('CREATE INDEX IF NOT EXISTS idx_speakers_meeting ON speakers(meeting_id)');
    await this.rdb.executeSql('CREATE INDEX IF NOT EXISTS idx_todos_meeting ON todos(meeting_id)');
    await this.rdb.executeSql('CREATE INDEX IF NOT EXISTS idx_docs_meeting ON documents(meeting_id)');
  }

  // ---------------------------------------------------------------------------
  // Settings
  // ---------------------------------------------------------------------------

  async loadSettings(): Promise<AppSettings> {
    const defaults: AppSettings = MeetingDatabase.defaultSettings();
    if (!this.prefs) return defaults;
    try {
      const raw: string = await this.prefs.get(AppConstants.SETTINGS_KEY, '') as string;
      if (!raw || raw.length === 0) return defaults;
      const parsed: AppSettings = JSON.parse(raw) as AppSettings;
      return {
        themeMode: parsed.themeMode === 'light' || parsed.themeMode === 'dark' || parsed.themeMode === 'system'
          ? parsed.themeMode : defaults.themeMode,
        liveViewEnabled: parsed.liveViewEnabled !== undefined ? parsed.liveViewEnabled : defaults.liveViewEnabled,
        strictOffline: parsed.strictOffline !== undefined ? parsed.strictOffline : defaults.strictOffline,
        privacyAccepted: parsed.privacyAccepted !== undefined ? parsed.privacyAccepted : defaults.privacyAccepted,
        onboardingSeen: parsed.onboardingSeen !== undefined ? parsed.onboardingSeen : defaults.onboardingSeen,
        proTier: parsed.proTier === 'monthly' || parsed.proTier === 'yearly' ? parsed.proTier : 'free',
        proExpireAt: parsed.proExpireAt !== undefined ? parsed.proExpireAt : 0,
        hotWords: parsed.hotWords ? parsed.hotWords : [],
        quotaMonthKey: parsed.quotaMonthKey ? parsed.quotaMonthKey : '',
        usedMinutes: parsed.usedMinutes !== undefined ? parsed.usedMinutes : 0,
        demoSeeded: parsed.demoSeeded !== undefined ? parsed.demoSeeded : false,
        lastBackupAt: parsed.lastBackupAt !== undefined ? parsed.lastBackupAt : 0
      };
    } catch (e) {
      hilog.warn(0x0000, LOG_TAG, 'load settings failed: %{public}s', `${e}`);
      return defaults;
    }
  }

  async saveSettings(settings: AppSettings): Promise<void> {
    if (!this.prefs) return;
    await this.prefs.put(AppConstants.SETTINGS_KEY, JSON.stringify(settings));
    await this.prefs.flush();
  }

  async saveCardSnapshot(json: string): Promise<void> {
    if (!this.prefs) return;
    await this.prefs.put(AppConstants.CARD_SNAPSHOT_KEY, json);
    await this.prefs.flush();
  }

  // ---------------------------------------------------------------------------
  // Meetings
  // ---------------------------------------------------------------------------

  async listMeetings(): Promise<MeetingRecord[]> {
    return this.queryMeetings(
      `SELECT * FROM meetings ORDER BY updated_at DESC`
    );
  }

  private async queryMeetings(sql: string, args: relationalStore.ValueType[] = []): Promise<MeetingRecord[]> {
    const list: MeetingRecord[] = [];
    if (!this.rdb) return list;
    const result: relationalStore.ResultSet = await this.rdb.querySql(sql, args);
    try {
      while (result.goToNextRow()) {
        list.push(this.mapMeeting(result));
      }
    } finally {
      result.close();
    }
    return list;
  }

  private mapMeeting(r: relationalStore.ResultSet): MeetingRecord {
    return {
      id: r.getString(r.getColumnIndex('id')),
      title: r.getString(r.getColumnIndex('title')),
      category: r.getString(r.getColumnIndex('category')) as MeetingCategory,
      status: r.getString(r.getColumnIndex('status')) as MeetingStatus,
      securityLevel: r.getString(r.getColumnIndex('security_level')) as SecurityLevel,
      createdAt: r.getLong(r.getColumnIndex('created_at')),
      updatedAt: r.getLong(r.getColumnIndex('updated_at')),
      durationMs: r.getLong(r.getColumnIndex('duration_ms')),
      speakerCount: r.getLong(r.getColumnIndex('speaker_count')),
      tags: this.parseStringArray(r.getString(r.getColumnIndex('tags'))),
      hasDocument: r.getLong(r.getColumnIndex('has_document')) === 1,
      docCode: r.getString(r.getColumnIndex('doc_code')),
      location: r.getString(r.getColumnIndex('location')),
      host: r.getString(r.getColumnIndex('host')),
      attendees: r.getString(r.getColumnIndex('attendees')),
      templateId: r.getString(r.getColumnIndex('template_id')) as DocTemplateId,
      polished: r.getLong(r.getColumnIndex('polished')) === 1,
      audioChunks: r.getLong(r.getColumnIndex('audio_chunks')),
      audioEncrypted: r.getLong(r.getColumnIndex('audio_encrypted')) === 1,
      isDemo: r.getLong(r.getColumnIndex('is_demo')) === 1
    };
  }

  async getMeeting(id: string): Promise<MeetingRecord | null> {
    const list: MeetingRecord[] = await this.queryMeetings(`SELECT * FROM meetings WHERE id = ?`, [id]);
    return list.length > 0 ? list[0] : null;
  }

  async upsertMeeting(m: MeetingRecord): Promise<void> {
    if (!this.rdb) return;
    const bucket: relationalStore.ValuesBucket = {
      'id': m.id,
      'title': m.title,
      'category': m.category,
      'status': m.status,
      'security_level': m.securityLevel,
      'created_at': m.createdAt,
      'updated_at': m.updatedAt,
      'duration_ms': m.durationMs,
      'speaker_count': m.speakerCount,
      'tags': JSON.stringify(m.tags),
      'has_document': m.hasDocument ? 1 : 0,
      'doc_code': m.docCode,
      'location': m.location,
      'host': m.host,
      'attendees': m.attendees,
      'template_id': m.templateId,
      'polished': m.polished ? 1 : 0,
      'audio_chunks': m.audioChunks,
      'audio_encrypted': m.audioEncrypted ? 1 : 0,
      'is_demo': m.isDemo ? 1 : 0
    };
    await this.rdb.insert('meetings', bucket, relationalStore.ConflictResolution.ON_CONFLICT_REPLACE);
  }

  async deleteMeeting(id: string): Promise<void> {
    if (!this.rdb) return;
    await this.rdb.executeSql('DELETE FROM meetings WHERE id = ?', [id]);
    await this.rdb.executeSql('DELETE FROM segments WHERE meeting_id = ?', [id]);
    await this.rdb.executeSql('DELETE FROM speakers WHERE meeting_id = ?', [id]);
    await this.rdb.executeSql('DELETE FROM todos WHERE meeting_id = ?', [id]);
    await this.rdb.executeSql('DELETE FROM entities WHERE meeting_id = ?', [id]);
    await this.rdb.executeSql('DELETE FROM documents WHERE meeting_id = ?', [id]);
  }

  async searchMeetingIds(query: string): Promise<string[]> {
    if (!this.rdb) return [];
    const pattern: string = `%${query}%`;
    const ids: string[] = [];
    const result: relationalStore.ResultSet = await this.rdb.querySql(
      `SELECT DISTINCT m.id AS id FROM meetings m
       LEFT JOIN segments s ON s.meeting_id = m.id
       LEFT JOIN speakers sp ON sp.id = s.speaker_id
       WHERE m.title LIKE ? OR s.text LIKE ? OR sp.label LIKE ?`,
      [pattern, pattern, pattern]
    );
    try {
      while (result.goToNextRow()) {
        ids.push(result.getString(result.getColumnIndex('id')));
      }
    } finally {
      result.close();
    }
    return ids;
  }

  // ---------------------------------------------------------------------------
  // Segments / speakers
  // ---------------------------------------------------------------------------

  async listSegments(meetingId: string): Promise<TranscriptSegment[]> {
    const list: TranscriptSegment[] = [];
    if (!this.rdb) return list;
    const result: relationalStore.ResultSet = await this.rdb.querySql(
      'SELECT * FROM segments WHERE meeting_id = ? ORDER BY start_ms ASC, rowid ASC', [meetingId]
    );
    try {
      while (result.goToNextRow()) {
        list.push({
          id: result.getString(result.getColumnIndex('id')),
          meetingId: result.getString(result.getColumnIndex('meeting_id')),
          speakerId: result.getString(result.getColumnIndex('speaker_id')),
          speakerIndex: result.getLong(result.getColumnIndex('speaker_index')),
          startMs: result.getLong(result.getColumnIndex('start_ms')),
          endMs: result.getLong(result.getColumnIndex('end_ms')),
          text: result.getString(result.getColumnIndex('text')),
          isEdited: result.getLong(result.getColumnIndex('is_edited')) === 1,
          markType: result.getString(result.getColumnIndex('mark_type')) as SegmentMark,
          barIndex: result.getLong(result.getColumnIndex('bar_index'))
        });
      }
    } finally {
      result.close();
    }
    return list;
  }

  async insertSegment(seg: TranscriptSegment): Promise<void> {
    if (!this.rdb) return;
    await this.rdb.insert('segments', {
      'id': seg.id,
      'meeting_id': seg.meetingId,
      'speaker_id': seg.speakerId,
      'speaker_index': seg.speakerIndex,
      'start_ms': seg.startMs,
      'end_ms': seg.endMs,
      'text': seg.text,
      'is_edited': seg.isEdited ? 1 : 0,
      'mark_type': seg.markType,
      'bar_index': seg.barIndex
    }, relationalStore.ConflictResolution.ON_CONFLICT_REPLACE);
  }

  async updateSegmentText(id: string, text: string): Promise<void> {
    if (!this.rdb) return;
    await this.rdb.executeSql('UPDATE segments SET text = ?, is_edited = 1 WHERE id = ?', [text, id]);
  }

  async updateSegmentMark(id: string, mark: SegmentMark): Promise<void> {
    if (!this.rdb) return;
    await this.rdb.executeSql('UPDATE segments SET mark_type = ? WHERE id = ?', [mark, id]);
  }

  async replaceSegments(meetingId: string, segments: TranscriptSegment[]): Promise<void> {
    if (!this.rdb) return;
    await this.rdb.executeSql('DELETE FROM segments WHERE meeting_id = ?', [meetingId]);
    for (let i = 0; i < segments.length; i++) {
      await this.insertSegment(segments[i]);
    }
  }

  async listSpeakers(meetingId: string): Promise<SpeakerProfile[]> {
    const list: SpeakerProfile[] = [];
    if (!this.rdb) return list;
    const result: relationalStore.ResultSet = await this.rdb.querySql(
      'SELECT * FROM speakers WHERE meeting_id = ? ORDER BY speaker_index ASC', [meetingId]
    );
    try {
      while (result.goToNextRow()) {
        list.push({
          id: result.getString(result.getColumnIndex('id')),
          meetingId: result.getString(result.getColumnIndex('meeting_id')),
          label: result.getString(result.getColumnIndex('label')),
          colorIndex: result.getLong(result.getColumnIndex('color_index')),
          speakerIndex: result.getLong(result.getColumnIndex('speaker_index'))
        });
      }
    } finally {
      result.close();
    }
    return list;
  }

  async upsertSpeaker(sp: SpeakerProfile): Promise<void> {
    if (!this.rdb) return;
    await this.rdb.insert('speakers', {
      'id': sp.id,
      'meeting_id': sp.meetingId,
      'label': sp.label,
      'color_index': sp.colorIndex,
      'speaker_index': sp.speakerIndex
    }, relationalStore.ConflictResolution.ON_CONFLICT_REPLACE);
  }

  async renameSpeaker(id: string, label: string): Promise<void> {
    if (!this.rdb) return;
    await this.rdb.executeSql('UPDATE speakers SET label = ? WHERE id = ?', [label, id]);
  }

  async mergeSpeakers(sourceId: string, targetId: string): Promise<void> {
    if (!this.rdb) return;
    await this.rdb.executeSql('UPDATE segments SET speaker_id = ? WHERE speaker_id = ?', [targetId, sourceId]);
    await this.rdb.executeSql('DELETE FROM speakers WHERE id = ?', [sourceId]);
  }

  // ---------------------------------------------------------------------------
  // Todos / entities
  // ---------------------------------------------------------------------------

  async listTodos(meetingId: string): Promise<ActionItem[]> {
    const list: ActionItem[] = [];
    if (!this.rdb) return list;
    const result: relationalStore.ResultSet = await this.rdb.querySql(
      'SELECT * FROM todos WHERE meeting_id = ? ORDER BY rowid ASC', [meetingId]
    );
    try {
      while (result.goToNextRow()) {
        list.push({
          id: result.getString(result.getColumnIndex('id')),
          meetingId: result.getString(result.getColumnIndex('meeting_id')),
          segmentId: result.getString(result.getColumnIndex('segment_id')),
          assignee: result.getString(result.getColumnIndex('assignee')),
          content: result.getString(result.getColumnIndex('content')),
          dueDateText: result.getString(result.getColumnIndex('due_text')),
          completed: result.getLong(result.getColumnIndex('completed')) === 1,
          calendarEventId: result.getString(result.getColumnIndex('calendar_event_id'))
        });
      }
    } finally {
      result.close();
    }
    return list;
  }

  async replaceTodos(meetingId: string, todos: ActionItem[]): Promise<void> {
    if (!this.rdb) return;
    await this.rdb.executeSql('DELETE FROM todos WHERE meeting_id = ?', [meetingId]);
    for (let i = 0; i < todos.length; i++) {
      const t: ActionItem = todos[i];
      await this.rdb.insert('todos', {
        'id': t.id,
        'meeting_id': t.meetingId,
        'segment_id': t.segmentId,
        'assignee': t.assignee,
        'content': t.content,
        'due_text': t.dueDateText,
        'completed': t.completed ? 1 : 0,
        'calendar_event_id': t.calendarEventId
      }, relationalStore.ConflictResolution.ON_CONFLICT_REPLACE);
    }
  }

  async setTodoCompleted(id: string, completed: boolean): Promise<void> {
    if (!this.rdb) return;
    await this.rdb.executeSql('UPDATE todos SET completed = ? WHERE id = ?', [completed ? 1 : 0, id]);
  }

  async setTodoCalendarId(id: string, calendarEventId: string): Promise<void> {
    if (!this.rdb) return;
    await this.rdb.executeSql('UPDATE todos SET calendar_event_id = ? WHERE id = ?', [calendarEventId, id]);
  }

  async listEntities(meetingId: string): Promise<ExtractedEntity[]> {
    const list: ExtractedEntity[] = [];
    if (!this.rdb) return list;
    const result: relationalStore.ResultSet = await this.rdb.querySql(
      'SELECT * FROM entities WHERE meeting_id = ? ORDER BY rowid ASC', [meetingId]
    );
    try {
      while (result.goToNextRow()) {
        list.push({
          id: result.getString(result.getColumnIndex('id')),
          meetingId: result.getString(result.getColumnIndex('meeting_id')),
          segmentId: result.getString(result.getColumnIndex('segment_id')),
          type: result.getString(result.getColumnIndex('type')) as EntityType,
          value: result.getString(result.getColumnIndex('value')),
          placeholder: result.getString(result.getColumnIndex('placeholder'))
        });
      }
    } finally {
      result.close();
    }
    return list;
  }

  async replaceEntities(meetingId: string, entities: ExtractedEntity[]): Promise<void> {
    if (!this.rdb) return;
    await this.rdb.executeSql('DELETE FROM entities WHERE meeting_id = ?', [meetingId]);
    for (let i = 0; i < entities.length; i++) {
      const e: ExtractedEntity = entities[i];
      await this.rdb.insert('entities', {
        'id': e.id,
        'meeting_id': e.meetingId,
        'segment_id': e.segmentId,
        'type': e.type,
        'value': e.value,
        'placeholder': e.placeholder
      }, relationalStore.ConflictResolution.ON_CONFLICT_REPLACE);
    }
  }

  // ---------------------------------------------------------------------------
  // Documents
  // ---------------------------------------------------------------------------

  async getDocument(meetingId: string, templateId: string): Promise<GeneratedDocument | null> {
    const list: GeneratedDocument[] = await this.queryDocuments(
      'SELECT * FROM documents WHERE meeting_id = ? AND template_id = ?', [meetingId, templateId]
    );
    return list.length > 0 ? list[0] : null;
  }

  async listDocuments(meetingId: string): Promise<GeneratedDocument[]> {
    return this.queryDocuments('SELECT * FROM documents WHERE meeting_id = ? ORDER BY updated_at DESC', [meetingId]);
  }

  private async queryDocuments(sql: string, args: relationalStore.ValueType[]): Promise<GeneratedDocument[]> {
    const list: GeneratedDocument[] = [];
    if (!this.rdb) return list;
    const result: relationalStore.ResultSet = await this.rdb.querySql(sql, args);
    try {
      while (result.goToNextRow()) {
        list.push({
          id: result.getString(result.getColumnIndex('id')),
          meetingId: result.getString(result.getColumnIndex('meeting_id')),
          templateId: result.getString(result.getColumnIndex('template_id')) as DocTemplateId,
          title: result.getString(result.getColumnIndex('title')),
          blocks: this.parseBlocks(result.getString(result.getColumnIndex('blocks_json'))),
          plainText: result.getString(result.getColumnIndex('plain_text')),
          version: result.getLong(result.getColumnIndex('version')),
          source: result.getString(result.getColumnIndex('source')),
          updatedAt: result.getLong(result.getColumnIndex('updated_at'))
        });
      }
    } finally {
      result.close();
    }
    return list;
  }

  async saveDocument(doc: GeneratedDocument): Promise<void> {
    if (!this.rdb) return;
    await this.rdb.insert('documents', {
      'id': doc.id,
      'meeting_id': doc.meetingId,
      'template_id': doc.templateId,
      'title': doc.title,
      'blocks_json': JSON.stringify(doc.blocks),
      'plain_text': doc.plainText,
      'version': doc.version,
      'source': doc.source,
      'updated_at': doc.updatedAt
    }, relationalStore.ConflictResolution.ON_CONFLICT_REPLACE);
  }

  // ---------------------------------------------------------------------------
  // Audit
  // ---------------------------------------------------------------------------

  async appendAudit(log: NetworkAuditLog): Promise<void> {
    if (!this.rdb) return;
    await this.rdb.insert('audit_logs', {
      'id': log.id,
      'timestamp': log.timestamp,
      'purpose': log.purpose,
      'payload_bytes': log.payloadBytes,
      'desensitized_count': log.desensitizedCount,
      'result': log.result,
      'note': log.note
    }, relationalStore.ConflictResolution.ON_CONFLICT_REPLACE);
  }

  async listAudit(limit: number): Promise<NetworkAuditLog[]> {
    const list: NetworkAuditLog[] = [];
    if (!this.rdb) return list;
    const result: relationalStore.ResultSet = await this.rdb.querySql(
      'SELECT * FROM audit_logs ORDER BY timestamp DESC LIMIT ?', [limit]
    );
    try {
      while (result.goToNextRow()) {
        list.push({
          id: result.getString(result.getColumnIndex('id')),
          timestamp: result.getLong(result.getColumnIndex('timestamp')),
          purpose: result.getString(result.getColumnIndex('purpose')),
          payloadBytes: result.getLong(result.getColumnIndex('payload_bytes')),
          desensitizedCount: result.getLong(result.getColumnIndex('desensitized_count')),
          result: result.getString(result.getColumnIndex('result')),
          note: result.getString(result.getColumnIndex('note'))
        });
      }
    } finally {
      result.close();
    }
    return list;
  }

  // ---------------------------------------------------------------------------
  // Wipe
  // ---------------------------------------------------------------------------

  async wipeAll(): Promise<void> {
    if (!this.rdb) return;
    const tables: string[] = ['meetings', 'segments', 'speakers', 'todos', 'entities', 'documents', 'audit_logs'];
    for (let i = 0; i < tables.length; i++) {
      await this.rdb.executeSql(`DELETE FROM ${tables[i]}`);
    }
  }

  private parseStringArray(raw: string): string[] {
    try {
      const parsed: string[] = JSON.parse(raw) as string[];
      return parsed ? parsed : [];
    } catch (_e) {
      return [];
    }
  }

  private parseBlocks(raw: string): DocBlock[] {
    try {
      const parsed: DocBlock[] = JSON.parse(raw) as DocBlock[];
      return parsed ? parsed : [];
    } catch (_e) {
      return [];
    }
  }
}
