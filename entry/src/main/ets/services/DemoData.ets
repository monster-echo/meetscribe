import { ActionItem, DocTemplateId, MeetingCategory, MeetingRecord, SecurityLevel, SegmentMark, SpeakerProfile, TranscriptSegment } from '../common/Types';

export interface DemoSeed {
  meeting: MeetingRecord;
  segments: TranscriptSegment[];
  speakers: SpeakerProfile[];
  todos: ActionItem[];
}

function meeting(id: string, title: string, category: string, createdOffsetMs: number, durationMs: number,
  security: string, docCode: string, location: string, host: string, attendees: string,
  templateId: DocTemplateId): MeetingRecord {
  const created: number = Date.now() - createdOffsetMs;
  return {
    id: id,
    title: title,
    category: category as MeetingCategory,
    status: 'ready',
    securityLevel: security as SecurityLevel,
    createdAt: created,
    updatedAt: created,
    durationMs: durationMs,
    speakerCount: 0,
    tags: [],
    hasDocument: false,
    docCode: docCode,
    location: location,
    host: host,
    attendees: attendees,
    templateId: templateId,
    polished: false,
    audioChunks: 0,
    audioEncrypted: true,
    isDemo: true
  };
}

function speaker(meetingId: string, index: number, label: string): SpeakerProfile {
  return {
    id: `${meetingId}_spk${index}`,
    meetingId: meetingId,
    label: label,
    colorIndex: index - 1,
    speakerIndex: index
  };
}

function segment(meetingId: string, index: number, speakerIndex: number, startMs: number, endMs: number,
  text: string, mark: string, barIndex: number): TranscriptSegment {
  return {
    id: `${meetingId}_seg${index}`,
    meetingId: meetingId,
    speakerId: `${meetingId}_spk${speakerIndex}`,
    speakerIndex: speakerIndex,
    startMs: startMs,
    endMs: endMs,
    text: text,
    isEdited: false,
    markType: mark as SegmentMark,
    barIndex: barIndex
  };
}

function todo(meetingId: string, index: number, segmentIndex: number, assignee: string, content: string,
  due: string, completed: boolean): ActionItem {
  return {
    id: `${meetingId}_todo${index}`,
    meetingId: meetingId,
    segmentId: `${meetingId}_seg${segmentIndex}`,
    assignee: assignee,
    content: content,
    dueDateText: due,
    completed: completed,
    calendarEventId: ''
  };
}

/**
 * 首次启动的示例数据。
 *
 * 示例与真实录音走同一条数据/模板/导出链路，只是 isDemo = true；用户抹除后不会自动回填。
 */
export class DemoData {
  static build(): DemoSeed[] {
    const list: DemoSeed[] = [];

    const m1: MeetingRecord = meeting('demo_m1', '四季度安全生产部署会', 'gov', 2 * 60 * 60 * 1000,
      48 * 60 * 1000 + 12000, 'normal', '市安委纪〔2026〕18号', '机关三楼第一会议室', '王建国',
      '李明远、张晓峰、陈静等 5 人', 'minutes');
    const m1Speakers: SpeakerProfile[] = [
      speaker('demo_m1', 1, '王建国'), speaker('demo_m1', 2, '李明远'), speaker('demo_m1', 3, '张晓峰'),
      speaker('demo_m1', 4, '陈静'), speaker('demo_m1', 5, '刘工')
    ];
    const m1Segments: TranscriptSegment[] = [
      segment('demo_m1', 1, 1, 135000, 148000,
        '各科室围绕安全生产月制定隐患排查方案，务必于 12月5日 前报送办公室汇总。', 'none', 6),
      segment('demo_m1', 2, 2, 522000, 539000,
        '前期已梳理出 12 处重点风险点位，预计专项整改经费约 45万元，申请列入季度预算。', 'important', 15),
      segment('demo_m1', 3, 3, 969000, 986000,
        '财务科将在 本周五 下班前完成 120万元 应急储备金拨付核对表。', 'none', 26),
      segment('demo_m1', 4, 1, 1445000, 1462000,
        '原则同意上述预算安排，请督查室下周三开展首轮现场抽查并通报结果。', 'important', 36)
    ];
    m1.speakerCount = 5;
    const m1Todos: ActionItem[] = [
      todo('demo_m1', 1, 1, '各科室', '报送隐患排查方案（各科室 · 12月5日）', '12月5日', false),
      todo('demo_m1', 2, 3, '张晓峰', '提交 120 万元储备金核对表（张晓峰 · 周五）', '本周五', false),
      todo('demo_m1', 3, 4, '督查室', '组织首轮安全生产现场抽查（督查室 · 下周三）', '下周三', true)
    ];
    list.push({ meeting: m1, segments: m1Segments, speakers: m1Speakers, todos: m1Todos });

    const m2: MeetingRecord = meeting('demo_m2', '华东大客户年度续约沟通', 'biz', 26 * 60 * 60 * 1000,
      32 * 60 * 1000 + 40000, 'normal', '商纪字〔2026〕42号', '线上加密会议室', '陈涛',
      '林悦、客户采购总监周总', 'visit');
    m2.speakerCount = 3;
    const m2Speakers: SpeakerProfile[] = [
      speaker('demo_m2', 1, '陈涛'), speaker('demo_m2', 2, '周总'), speaker('demo_m2', 3, '林悦')
    ];
    const m2Segments: TranscriptSegment[] = [
      segment('demo_m2', 1, 1, 190000, 206000,
        '本年度私有化席位计划扩容至 800套，希望在 12月15日 前完成合同法务会签。', 'none', 8),
      segment('demo_m2', 2, 2, 862000, 879000,
        '阶梯报价维持年费 68万元，含三年端侧离线模型维护支持。', 'important', 22),
      segment('demo_m2', 3, 3, 1610000, 1625000,
        '保密补充协议条款已核对无误，明日上午发正式盖章扫描件。', 'none', 35)
    ];
    const m2Todos: ActionItem[] = [
      todo('demo_m2', 1, 1, '陈涛', '发送 800 席位正式阶梯报价单（陈涛 · 今日）', '今天', false),
      todo('demo_m2', 2, 3, '林悦', '出具保密补充协议审定稿（林悦 · 明日）', '明天', false)
    ];
    list.push({ meeting: m2, segments: m2Segments, speakers: m2Speakers, todos: m2Todos });

    const m3: MeetingRecord = meeting('demo_m3', '涉密采购合同法务复核笔录', 'gov', 2 * 24 * 60 * 60 * 1000,
      26 * 60 * 1000 + 5000, 'confidential', '法审纪〔2026〕09号', '律所二号谈话室', '林悦',
      '项目负责人赵敏', 'record');
    m3.speakerCount = 2;
    const m3Speakers: SpeakerProfile[] = [
      speaker('demo_m3', 1, '林悦'), speaker('demo_m3', 2, '赵敏')
    ];
    const m3Segments: TranscriptSegment[] = [
      segment('demo_m3', 1, 1, 258000, 276000,
        '违约金上限条款建议调整为合同总额的 20%，明确数据不出本地硬件边界。', 'important', 11),
      segment('demo_m3', 2, 2, 1120000, 1136000,
        '同意按该意见修订附件三验收标准，周五前提交定稿。', 'none', 30)
    ];
    const m3Todos: ActionItem[] = [
      todo('demo_m3', 1, 2, '赵敏', '修订合同附件三数据验收条款（赵敏 · 周五）', '本周五', false)
    ];
    list.push({ meeting: m3, segments: m3Segments, speakers: m3Speakers, todos: m3Todos });

    const m4: MeetingRecord = meeting('demo_m4', '产品端侧模型功耗评审会', 'biz', 4 * 24 * 60 * 60 * 1000,
      41 * 60 * 1000 + 18000, 'normal', '研纪〔2026〕11号', '研发中心 B402', '周工',
      '音频组、NPU 推理组', 'minutes');
    m4.speakerCount = 2;
    const m4Speakers: SpeakerProfile[] = [
      speaker('demo_m4', 1, '周工'), speaker('demo_m4', 2, '刘工')
    ];
    const m4Segments: TranscriptSegment[] = [
      segment('demo_m4', 1, 1, 390000, 407000,
        '切换至 NPU 混合精度算子后，息屏连续录音一小时功耗降至 6.8%。', 'none', 14),
      segment('demo_m4', 2, 2, 1752000, 1769000,
        '10 秒分片加密落盘压测连续 6小时 零丢帧，可进入发版回归。', 'important', 33)
    ];
    const m4Todos: ActionItem[] = [
      todo('demo_m4', 1, 2, '周工', '输出 NPU 功耗回归测试报告（周工 · 周四）', '周四', true)
    ];
    list.push({ meeting: m4, segments: m4Segments, speakers: m4Speakers, todos: m4Todos });
    return list;
  }
}
