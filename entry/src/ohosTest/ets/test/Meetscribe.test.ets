import { describe, it, expect } from '@ohos/hypium';
import { Formatters } from '../../../main/ets/common/Formatters';
import { Desensitizer, LocalPolisher, TemplateEngine, TextAnalyzer } from '../../../main/ets/services/Engine';
import { ExtractedEntity, MeetingRecord, SpeakerProfile, TranscriptSegment } from '../../../main/ets/common/Types';

function segment(text: string): TranscriptSegment {
  return {
    id: 'seg_1',
    meetingId: 'meeting_1',
    speakerId: 'spk_1',
    speakerIndex: 0,
    startMs: 0,
    endMs: 1000,
    text: text,
    isEdited: false,
    markType: 'none',
    barIndex: 0
  };
}

export default function meetscribeTest() {
  describe('MeetScribeUnit', () => {
    it('formatsDuration', 0, () => {
      expect(Formatters.formatDuration(0)).assertEqual('00:00');
      expect(Formatters.formatDuration(65_000)).assertEqual('01:05');
      expect(Formatters.formatHMS(3_661_000)).assertEqual('01:01:01');
    });

    it('extractsEntitiesAndTodos', 0, () => {
      const speakers: SpeakerProfile[] = [{
        id: 'spk_1', meetingId: 'meeting_1', label: '王建国',
        colorIndex: 0, speakerIndex: 0
      }];
      const text = '王建国：请务必于12月5日前向办公室报送预算，涉及金额45万元。';
      const result = new TextAnalyzer().analyze('meeting_1', [segment(text)], speakers);
      expect(result.entities.length > 0).assertTrue();
      expect(result.todos.length > 0).assertTrue();
      expect(result.todos[0].content.length > 0).assertTrue();
    });

    it('masksAndRestoresEntities', 0, () => {
      const entity: ExtractedEntity = {
        id: 'ent_1', meetingId: 'meeting_1', segmentId: 'seg_1',
        type: 'person', value: '王建国', placeholder: '[人名_1]'
      };
      const tool = new Desensitizer();
      const masked = tool.mask('请王建国核对预算', [entity]);
      expect(masked.maskedText).assertEqual('请[人名_1]核对预算');
      expect(tool.restore(masked.maskedText, masked.mappings)).assertEqual('请王建国核对预算');
    });

    it('polishesSpokenChinese', 0, () => {
      const result = new LocalPolisher().polish('然后就是我们要尽快搞一下预算');
      expect(result.text.indexOf('然后就是') < 0).assertTrue();
      expect(result.text.indexOf('我们要') < 0).assertTrue();
      expect(result.changes.length > 0).assertTrue();
    });
  });
}

export function meetscribeIntegrationTest() {
  describe('MeetScribeIntegration', () => {
    it('analyzesThenGeneratesMinutes', 0, () => {
      const speakers: SpeakerProfile[] = [{
        id: 'spk_1', meetingId: 'meeting_1', label: '王建国', colorIndex: 0, speakerIndex: 0
      }];
      const text = '王建国：请务必于12月5日前向办公室报送预算，涉及金额45万元。';
      const analysis = new TextAnalyzer().analyze('meeting_1', [segment(text)], speakers);
      const meeting: MeetingRecord = {
        id: 'meeting_1', title: '四季度安全生产部署会', category: 'gov',
        status: 'ready', securityLevel: 'normal',
        createdAt: 1_760_000_000_000, updatedAt: 1_760_000_000_000, durationMs: 60_000,
        speakerCount: 1, tags: [], hasDocument: false, docCode: '', location: '会议室',
        host: '王建国', attendees: '王建国', templateId: 'minutes',
        polished: false, audioChunks: 0, audioEncrypted: false, isDemo: false
      };
      const doc = new TemplateEngine().generate(meeting, [segment(text)], speakers,
        analysis.todos, analysis.entities, 'minutes');
      expect(doc.blocks.length > 5).assertTrue();
      expect(doc.plainText.indexOf('四季度安全生产部署会') >= 0).assertTrue();
    });
  });
}
