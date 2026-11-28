import { AppConstants } from '../common/Constants';
import { Formatters } from '../common/Formatters';
import {
  ActionItem,
  DocBlock,
  DocBlockKind,
  DocTemplateId,
  EntityType,
  ExtractedEntity,
  GeneratedDocument,
  MeetingRecord,
  PolishChange,
  PolishPreview,
  SpeakerProfile,
  TranscriptSegment
} from '../common/Types';

let uidSeed: number = 0;

function uid(prefix: string): string {
  uidSeed++;
  return `${prefix}_${Date.now().toString(36)}_${uidSeed}`;
}

const SURNAMES: string = '赵钱孙李周吴郑王冯陈褚卫蒋沈韩杨朱秦尤许何吕施张孔曹严华金魏陶姜谢邹喻柏水窦章云苏潘葛奚范彭郎鲁韦昌马苗凤花方俞任袁柳鲍史唐费廉岑薛雷贺倪汤滕殷罗毕郝邬安常乐于时傅皮卞齐康伍余元卜顾孟平黄和穆萧尹姚邵湛汪祁毛禹狄米贝明臧计伏成戴谈宋茅庞熊纪舒屈项祝董梁杜阮蓝闵席季麻强贾路娄危江童颜郭梅盛林刁钟徐邱骆高夏蔡田樊胡凌霍虞万支柯管卢莫经房裘缪干解应宗丁宣邓郁单杭洪包诸左石崔吉钮龚程嵇邢滑裴陆荣翁荀羊於惠甄曲家封芮羿储靳汲邴糜松井段富巫乌焦巴弓牧隗山谷车侯宓蓬全郗班仰秋仲伊宫宁仇栾暴甘钭厉戎祖武符刘景詹束龙叶幸司韶郜黎蓟薄印宿白怀蒲邰从鄂索咸籍赖卓蔺屠蒙池乔阴郁胥能苍双闻莘党翟谭贡劳逄姬申扶堵冉宰郦雍却璩桑桂濮牛寿通边扈燕冀郏浦尚农温别庄晏柴瞿阎充慕连茹习宦艾鱼容向古易慎戈廖庾终暨居衡步都耿满弘匡国文寇广禄阙东欧殳沃利蔚越夔隆师巩厍聂晁勾敖融冷訾辛阚那简饶空曾毋沙乜养鞠须丰巢关蒯相查后荆红游竺权逯盖益桓公';

const TODO_HINTS: string[] = ['请', '务必', '需要', '负责', '牵头', '落实', '完成', '报送', '提交', '安排',
  '跟进', '对接', '组织', '通知', '整改', '排查', '核对', '印发', '研究', '推进'];

const KEY_HINTS: string[] = ['决定', '同意', '要求', '务必', '明确', '部署', '预算', '完成', '安全', '风险',
  '整改', '客户', '合同', '结论', '计划', '资金', '责任人', '节点'];

export interface AnalysisResult {
  entities: ExtractedEntity[];
  todos: ActionItem[];
}

export interface PolishResult {
  text: string;
  changes: PolishChange[];
}

export interface RankedSentence {
  segmentId: string;
  text: string;
  startMs: number;
  score: number;
}

/**
 * 端侧规则分析：
 * - 实体：人名/机构/日期/金额/地点/电话；
 * - 待办：句中含有「请/务必/负责/报送/于…前」等指令句式；
 * - 关键句：用于纪要正文排序。
 *
 * 这是可解释的本地规则引擎，不联网、不调用云端模型；热词与实体结果都可回溯到原句。
 */
export class TextAnalyzer {
  analyze(meetingId: string, segments: TranscriptSegment[], speakers: SpeakerProfile[]): AnalysisResult {
    const entities: ExtractedEntity[] = [];
    const todoList: ActionItem[] = [];
    const seenEntity: string[] = [];
    const seenTodo: string[] = [];
    const personNames: string[] = [];
    for (let i = 0; i < speakers.length; i++) {
      const label: string = speakers[i].label;
      if (label.length > 0 && !label.startsWith('发言人')) personNames.push(label);
    }
    const counters: Map<string, number> = new Map<string, number>();

    for (let i = 0; i < segments.length; i++) {
      const seg: TranscriptSegment = segments[i];
      this.collectEntities(meetingId, seg, personNames, entities, seenEntity, counters);
      this.collectTodos(meetingId, seg, speakers, todoList, seenTodo);
    }
    return { entities: entities, todos: todoList };
  }

  private addEntity(meetingId: string, segId: string, type: string, value: string,
    entities: ExtractedEntity[], seen: string[], counters: Map<string, number>): void {
    const trimmed: string = value.trim();
    if (trimmed.length < 2) return;
    const key: string = `${type}|${trimmed}|${segId}`;
    if (seen.indexOf(key) >= 0) return;
    seen.push(key);
    const next: number = (counters.get(type) ? counters.get(type) as number : 0) + 1;
    counters.set(type, next);
    const typeName: string = type === 'person' ? '人名' : type === 'org' ? '机构' : type === 'date' ? '日期'
      : type === 'money' ? '金额' : type === 'location' ? '地点' : '电话';
    entities.push({
      id: uid('ent'),
      meetingId: meetingId,
      segmentId: segId,
      type: type as EntityType,
      value: trimmed,
      placeholder: `[${typeName}_${next}]`
    });
  }

  private collectEntities(meetingId: string, seg: TranscriptSegment, personNames: string[],
    entities: ExtractedEntity[], seen: string[], counters: Map<string, number>): void {
    const text: string = seg.text;
    const known: string[] = personNames.concat(['王建国', '李明远', '张晓峰', '陈静', '林悦', '陈涛', '赵敏', '周工', '刘工']);
    for (let i = 0; i < known.length; i++) {
      if (known[i].length >= 2 && text.indexOf(known[i]) >= 0) {
        this.addEntity(meetingId, seg.id, 'person', known[i], entities, seen, counters);
      }
    }

    const personRe: RegExp = new RegExp(`([${SURNAMES}][\\u4e00-\\u9fa5]{1,2}?)(主任|经理|总监|律师|科长|处长|局长|院长|书记|部长|老师|工|总)`, 'g');
    let pm: RegExpExecArray | null = personRe.exec(text);
    while (pm !== null) {
      this.addEntity(meetingId, seg.id, 'person', `${pm[1]}${pm[2]}`, entities, seen, counters);
      pm = personRe.exec(text);
    }

    const orgRe: RegExp = new RegExp('([\\u4e00-\\u9fa5]{2,12}(?:公司|集团|委员会|办公室|管理局|事务局|财政局|法院|检察院|银行|医院|学校|中心|研究院|事务所))', 'g');
    let om: RegExpExecArray | null = orgRe.exec(text);
    while (om !== null) {
      this.addEntity(meetingId, seg.id, 'org', om[1], entities, seen, counters);
      om = orgRe.exec(text);
    }

    const dateRe: RegExp = new RegExp('(\\d{4}年\\d{1,2}月\\d{1,2}日|\\d{1,2}月\\d{1,2}日|(?:本周|下周|上周)[一二三四五六日天]|(?:今天|明天|后天|昨天)|星期[一二三四五六日天])', 'g');
    let dm: RegExpExecArray | null = dateRe.exec(text);
    while (dm !== null) {
      this.addEntity(meetingId, seg.id, 'date', dm[1], entities, seen, counters);
      dm = dateRe.exec(text);
    }

    const moneyRe: RegExp = new RegExp('(\\d+(?:\\.\\d+)?\\s*(?:亿元|万元|元|万|亿))', 'g');
    let mm: RegExpExecArray | null = moneyRe.exec(text);
    while (mm !== null) {
      this.addEntity(meetingId, seg.id, 'money', mm[1], entities, seen, counters);
      mm = moneyRe.exec(text);
    }

    const locRe: RegExp = new RegExp('([\\u4e00-\\u9fa5]{2,10}(?:会议室|办公室|谈话室|会议室|大厅|中心|楼|室))', 'g');
    let lm: RegExpExecArray | null = locRe.exec(text);
    while (lm !== null) {
      if (lm[1].length >= 4) this.addEntity(meetingId, seg.id, 'location', lm[1], entities, seen, counters);
      lm = locRe.exec(text);
    }

    const phoneRe: RegExp = new RegExp('(1[3-9]\\d{9})', 'g');
    let phm: RegExpExecArray | null = phoneRe.exec(text);
    while (phm !== null) {
      this.addEntity(meetingId, seg.id, 'phone', phm[1], entities, seen, counters);
      phm = phoneRe.exec(text);
    }
  }

  private collectTodos(meetingId: string, seg: TranscriptSegment, speakers: SpeakerProfile[],
    todos: ActionItem[], seen: string[]): void {
    const sentences: string[] = seg.text.split(new RegExp('[。！？；\\n]'));
    for (let i = 0; i < sentences.length; i++) {
      const sentence: string = sentences[i].trim();
      if (sentence.length < 8) continue;
      let score: number = 0;
      for (let h = 0; h < TODO_HINTS.length; h++) {
        if (sentence.indexOf(TODO_HINTS[h]) >= 0) score++;
      }
      if (score === 0) continue;
      const key: string = sentence.substring(0, 10);
      if (seen.indexOf(key) >= 0) continue;
      seen.push(key);
      let assignee: string = '';
      const assignRe: RegExp = new RegExp('请([\\u4e00-\\u9fa5]{2,4}?)(?:负责|牵头|落实|于|在|把|将)');
      const am: RegExpExecArray | null = assignRe.exec(sentence);
      if (am) assignee = am[1];
      if (assignee.length === 0) {
        for (let s = 0; s < speakers.length; s++) {
          const label: string = speakers[s].label;
          if (label.length >= 2 && !label.startsWith('发言人') && sentence.indexOf(label) >= 0) {
            assignee = label;
            break;
          }
        }
      }
      let due: string = '';
      const dueRe: RegExp = new RegExp('(\\d{1,2}月\\d{1,2}日|(?:本周|下周)[一二三四五六日天]|本周五|下周三|今天|明天|周五前|下周三前)');
      const dum: RegExpExecArray | null = dueRe.exec(sentence);
      if (dum) due = dum[1];
      let content: string = sentence;
      if (content.length > 90) content = `${content.substring(0, 90)}…`;
      todos.push({
        id: uid('todo'),
        meetingId: meetingId,
        segmentId: seg.id,
        assignee: assignee,
        content: content,
        dueDateText: due,
        completed: false,
        calendarEventId: ''
      });
      if (todos.length >= 12) return;
    }
  }

  rankSentences(segments: TranscriptSegment[], limit: number): RankedSentence[] {
    const ranked: RankedSentence[] = [];
    for (let i = 0; i < segments.length; i++) {
      const text: string = segments[i].text.trim();
      if (text.length < 8) continue;
      let score: number = 0;
      for (let k = 0; k < KEY_HINTS.length; k++) {
        if (text.indexOf(KEY_HINTS[k]) >= 0) score += 2;
      }
      if (text.length > 40) score += 1;
      if (text.indexOf('请') >= 0 || text.indexOf('务必') >= 0) score += 2;
      if (score === 0) score = 1;
      ranked.push({ segmentId: segments[i].id, text: text, startMs: segments[i].startMs, score: score });
    }
    ranked.sort((a: RankedSentence, b: RankedSentence) => {
      if (b.score !== a.score) return b.score - a.score;
      return a.startMs - b.startMs;
    });
    const selected: RankedSentence[] = ranked.slice(0, Math.max(1, limit));
    selected.sort((a: RankedSentence, b: RankedSentence) => a.startMs - b.startMs);
    return selected;
  }

  keyFacts(entities: ExtractedEntity[]): string {
    const parts: string[] = [];
    for (let i = 0; i < entities.length && parts.length < 6; i++) {
      parts.push(entities[i].value);
    }
    return parts.join('、');
  }
}

/** 本地公文生成：不联网、可解释、所有段落可追溯到原句时间戳。 */
export class TemplateEngine {
  generate(meeting: MeetingRecord, segments: TranscriptSegment[], speakers: SpeakerProfile[],
    todos: ActionItem[], entities: ExtractedEntity[], templateId: DocTemplateId): GeneratedDocument {
    const ranked: RankedSentence[] = new TextAnalyzer().rankSentences(segments, 5);
    const blocks: DocBlock[] = [];
    const title: string = this.buildTitle(meeting, templateId);
    blocks.push(this.block('title', title));
    if (templateId === 'notice') {
      blocks.push(this.block('code', meeting.docCode.length > 0 ? meeting.docCode : Formatters.docCode(meeting.id, meeting.createdAt)));
    }
    if (templateId === 'notice') {
      blocks.push(this.block('redRule', ''));
    }
    if (templateId === 'minutes' || templateId === 'notice' || templateId === 'report' || templateId === 'visit' || templateId === 'record') {
      const dateText: string = `${Formatters.formatDateCN(meeting.createdAt)} ${Formatters.weekdayCN(meeting.createdAt)}`;
      blocks.push(this.block('meta', `时　间：${dateText}`));
      blocks.push(this.block('meta', `地　点：${meeting.location.length > 0 ? meeting.location : '（未填写）'}`));
      blocks.push(this.block('meta', `主　持：${meeting.host.length > 0 ? meeting.host : this.firstSpeaker(speakers)}　　出　席：${meeting.attendees.length > 0 ? meeting.attendees : this.allSpeakers(speakers)}`));
    }

    if (templateId === 'minutes') {
      this.minutesBody(blocks, ranked, todos, speakers);
    } else if (templateId === 'notice') {
      this.noticeBody(blocks, meeting, ranked, todos);
    } else if (templateId === 'outline') {
      this.outlineBody(blocks, ranked, todos);
    } else if (templateId === 'visit') {
      this.visitBody(blocks, ranked, todos, meeting);
    } else if (templateId === 'record') {
      this.recordBody(blocks, meeting, segments, speakers);
    } else if (templateId === 'weekly') {
      this.weeklyBody(blocks, meeting, ranked, todos);
    } else {
      this.reportBody(blocks, meeting, ranked, todos, entities.length);
    }

    const doc: GeneratedDocument = {
      id: `${meeting.id}_${templateId}`,
      meetingId: meeting.id,
      templateId: templateId,
      title: title,
      blocks: blocks,
      plainText: this.plainText(blocks),
      version: 1,
      source: 'local_offline',
      updatedAt: Date.now()
    };
    return doc;
  }

  private minutesBody(blocks: DocBlock[], ranked: RankedSentence[], todos: ActionItem[], speakers: SpeakerProfile[]): void {
    blocks.push(this.block('heading', '一、会议议定事项'));
    if (ranked.length === 0) {
      blocks.push(this.block('paragraph', '本次会议暂未形成可提取的议定事项。'));
    } else {
      for (let i = 0; i < ranked.length; i++) {
        const prefix: string = i === 0 ? '（一）' : i === 1 ? '（二）' : i === 2 ? '（三）' : i === 3 ? '（四）' : '（五）';
        const b: DocBlock = this.block('paragraph', `${prefix}${this.clean(ranked[i].text)}`);
        b.refSegmentId = ranked[i].segmentId;
        b.refTimeMs = ranked[i].startMs;
        blocks.push(b);
      }
    }
    blocks.push(this.block('heading', '二、督办事项'));
    if (todos.length === 0) {
      blocks.push(this.block('paragraph', '本次会议未识别到明确督办事项，可在待办中手动补充。'));
    } else {
      for (let i = 0; i < todos.length; i++) {
        const b: DocBlock = this.block('todo', todos[i].content);
        b.todoId = todos[i].id;
        blocks.push(b);
      }
    }
    if (todos.length > 0) {
      blocks.push(this.block('paragraph', '请各责任单位对照上述事项明确节点、闭环报送，办公室将按周调度督办。'));
    }
    blocks.push(this.block('signoff', `${Formatters.formatDateCN(Date.now())}`));
  }

  private noticeBody(blocks: DocBlock[], meeting: MeetingRecord, ranked: RankedSentence[], todos: ActionItem[]): void {
    blocks.push(this.block('paragraph', '各处室、直属各单位：'));
    blocks.push(this.block('paragraph', `根据「${meeting.title}」会议部署，现就近期重点工作通知如下：`));
    blocks.push(this.block('heading', '一、严格时间节点'));
    const first: string = ranked.length > 0 ? this.clean(ranked[0].text) : '请各单位对照职责分工，按时完成各项任务。';
    const p1: DocBlock = this.block('paragraph', `请各单位对照职责分工，于会后 3 个工作日内完成台账报送，逾期将予以通报。${first}`);
    if (ranked.length > 0) {
      p1.refSegmentId = ranked[0].segmentId;
      p1.refTimeMs = ranked[0].startMs;
    }
    blocks.push(p1);
    blocks.push(this.block('heading', '二、规范资金使用'));
    const second: string = ranked.length > 1 ? this.clean(ranked[1].text) : '专项经费须专款专用，财务部门按流程完成拨付核验。';
    const p2: DocBlock = this.block('paragraph', `专项整改预算专款专用，财务部门须于本周五前完成拨付核验。${second}`);
    if (ranked.length > 1) {
      p2.refSegmentId = ranked[1].segmentId;
      p2.refTimeMs = ranked[1].startMs;
    }
    blocks.push(p2);
    blocks.push(this.block('heading', '三、强化督办问效'));
    if (todos.length > 0) {
      blocks.push(this.block('paragraph', `督查室将对 ${todos.length} 项督办事项开展首轮现场抽查，重点核查整改闭环与资金拨付进度。`));
    } else {
      blocks.push(this.block('paragraph', '督查室将对重点事项开展现场抽查，重点核查整改闭环与资金拨付进度。'));
    }
    blocks.push(this.block('signoff', `综合办公室\n${Formatters.formatDateCN(Date.now())}`));
  }

  private outlineBody(blocks: DocBlock[], ranked: RankedSentence[], todos: ActionItem[]): void {
    blocks.push(this.block('heading', '一、核心结论'));
    if (ranked.length === 0) {
      blocks.push(this.block('bullet', '本次会议未形成明确结论，建议补充讨论后再次生成。'));
    } else {
      for (let i = 0; i < Math.min(2, ranked.length); i++) {
        blocks.push(this.block('bullet', this.clean(ranked[i].text)));
      }
    }
    blocks.push(this.block('heading', '二、资源保障'));
    const second: string = ranked.length > 2 ? this.clean(ranked[2].text) : '统筹专项经费与应急储备，确保关键节点前核对到位。';
    blocks.push(this.block('bullet', second));
    blocks.push(this.block('heading', '三、督导问效'));
    if (todos.length > 0) {
      blocks.push(this.block('bullet', `明确 ${todos.length} 项督办事项，按周调度、销号管理。`));
    } else {
      blocks.push(this.block('bullet', '明确责任人和完成节点，按周调度、销号管理。'));
    }
    blocks.push(this.block('signoff', Formatters.formatDateCN(Date.now())));
  }

  private visitBody(blocks: DocBlock[], ranked: RankedSentence[], todos: ActionItem[], meeting: MeetingRecord): void {
    blocks.push(this.block('heading', '一、客户诉求'));
    if (ranked.length === 0) {
      blocks.push(this.block('paragraph', '本次沟通未形成明确诉求记录。'));
    } else {
      blocks.push(this.block('paragraph', this.clean(ranked[0].text)));
    }
    blocks.push(this.block('heading', '二、商务结论'));
    if (ranked.length > 1) {
      const p: DocBlock = this.block('paragraph', this.clean(ranked[1].text));
      p.refSegmentId = ranked[1].segmentId;
      p.refTimeMs = ranked[1].startMs;
      blocks.push(p);
    } else {
      blocks.push(this.block('paragraph', '商务条款待进一步确认。'));
    }
    blocks.push(this.block('heading', '三、后续动作'));
    if (todos.length === 0) {
      blocks.push(this.block('paragraph', '暂无识别到后续动作，建议在会议结束后补充。'));
    } else {
      for (let i = 0; i < todos.length; i++) {
        const b: DocBlock = this.block('todo', todos[i].content);
        b.todoId = todos[i].id;
        blocks.push(b);
      }
    }
    blocks.push(this.block('signoff', `${meeting.host.length > 0 ? meeting.host : '销售团队'}\n${Formatters.formatDateCN(Date.now())}`));
  }

  private recordBody(blocks: DocBlock[], meeting: MeetingRecord, segments: TranscriptSegment[], speakers: SpeakerProfile[]): void {
    blocks.push(this.block('heading', '一、谈话参与人'));
    blocks.push(this.block('meta', `谈话人：${meeting.host.length > 0 ? meeting.host : this.firstSpeaker(speakers)}`));
    blocks.push(this.block('meta', `被谈话人：${meeting.attendees.length > 0 ? meeting.attendees : '（未填写）'}`));
    blocks.push(this.block('heading', '二、谈话要点'));
    const limit: number = Math.min(segments.length, 8);
    for (let i = 0; i < limit; i++) {
      const sp: string = this.speakerLabel(segments[i].speakerId, speakers);
      const b: DocBlock = this.block('paragraph', `${sp}：${this.clean(segments[i].text)}`);
      b.refSegmentId = segments[i].id;
      b.refTimeMs = segments[i].startMs;
      blocks.push(b);
    }
    if (limit === 0) {
      blocks.push(this.block('paragraph', '暂无谈话内容。'));
    }
    blocks.push(this.block('heading', '三、核对与签字'));
    blocks.push(this.block('paragraph', '以上笔录经双方核对无误。'));
    blocks.push(this.block('signoff', `谈话人签字：____________　　被谈话人签字：____________\n${Formatters.formatDateCN(Date.now())}`));
  }

  private weeklyBody(blocks: DocBlock[], meeting: MeetingRecord, ranked: RankedSentence[], todos: ActionItem[]): void {
    blocks.push(this.block('heading', '一、本周进展'));
    for (let i = 0; i < Math.min(3, ranked.length); i++) {
      blocks.push(this.block('bullet', this.clean(ranked[i].text)));
    }
    if (ranked.length === 0) blocks.push(this.block('bullet', '本周暂无会议结论。'));
    blocks.push(this.block('heading', '二、下周计划'));
    if (todos.length === 0) {
      blocks.push(this.block('bullet', '暂无待办，建议结合项目节点补充。'));
    } else {
      for (let i = 0; i < todos.length; i++) {
        const b: DocBlock = this.block('todo', todos[i].content);
        b.todoId = todos[i].id;
        blocks.push(b);
      }
    }
    blocks.push(this.block('heading', '三、风险与协调'));
    blocks.push(this.block('bullet', '对跨部门依赖事项提前预警，必要时提交周例会协调。'));
    blocks.push(this.block('signoff', `${meeting.host.length > 0 ? meeting.host : '汇报人'}\n${Formatters.formatDateCN(Date.now())}`));
  }

  private reportBody(blocks: DocBlock[], meeting: MeetingRecord, ranked: RankedSentence[], todos: ActionItem[], entityCount: number): void {
    blocks.push(this.block('heading', '一、基本情况'));
    const summary: string = ranked.length > 0 ? ranked[0].text : '按照工作安排，相关方面开展了专题研究。';
    blocks.push(this.block('paragraph', this.clean(summary)));
    blocks.push(this.block('heading', '二、主要情况'));
    if (entityCount > 0) {
      blocks.push(this.block('paragraph', `会议记录中识别到 ${entityCount} 处关键实体，已作为本报告的事实依据。`));
    }
    for (let i = 1; i < Math.min(3, ranked.length); i++) {
      blocks.push(this.block('bullet', this.clean(ranked[i].text)));
    }
    if (ranked.length <= 1) blocks.push(this.block('bullet', '相关数据与事实以会议记录原文为准。'));
    blocks.push(this.block('heading', '三、下一步建议'));
    if (todos.length > 0) {
      for (let i = 0; i < Math.min(4, todos.length); i++) {
        blocks.push(this.block('bullet', todos[i].content));
      }
    } else {
      blocks.push(this.block('bullet', '建议进一步明确责任分工与时间节点，形成闭环。'));
    }
    blocks.push(this.block('signoff', `${meeting.host.length > 0 ? meeting.host : '专题组'}\n${Formatters.formatDateCN(Date.now())}`));
  }

  private buildTitle(meeting: MeetingRecord, templateId: DocTemplateId): string {
    const title: string = meeting.title.trim();
    if (templateId === 'notice') {
      let base: string = title;
      if (base.endsWith('会')) base = base.substring(0, base.length - 1);
      return `关于抓紧落实${base}工作的通知`;
    }
    if (templateId === 'outline') return `${title} · 讲话提纲`;
    if (templateId === 'visit') return `${title}拜访纪要`;
    if (templateId === 'record') return `${title}谈话笔录`;
    if (templateId === 'weekly') return `${Formatters.formatDateShort(Date.now())} 周工作周报`;
    if (templateId === 'report') return `关于${title}的专题报告`;
    return `${title}纪要`;
  }

  private block(kind: DocBlockKind, text: string): DocBlock {
    return { id: uid('blk'), kind: kind, text: text, refSegmentId: '', refTimeMs: 0, todoId: '' };
  }

  private clean(text: string): string {
    let out: string = text.trim();
    while (out.length > 0 && (out.endsWith('。') || out.endsWith('，'))) {
      out = out.substring(0, out.length - 1);
    }
    return out.length > 0 ? `${out}。` : '';
  }

  private firstSpeaker(speakers: SpeakerProfile[]): string {
    return speakers.length > 0 ? speakers[0].label : '（未标注）';
  }

  private allSpeakers(speakers: SpeakerProfile[]): string {
    const parts: string[] = [];
    for (let i = 0; i < speakers.length; i++) parts.push(speakers[i].label);
    return parts.length > 0 ? parts.join('、') : '（未标注）';
  }

  private speakerLabel(speakerId: string, speakers: SpeakerProfile[]): string {
    for (let i = 0; i < speakers.length; i++) {
      if (speakers[i].id === speakerId) return speakers[i].label;
    }
    return '发言人';
  }

  private plainText(blocks: DocBlock[]): string {
    let out: string = '';
    for (let i = 0; i < blocks.length; i++) {
      if (blocks[i].kind === 'title') out += `${blocks[i].text}\n\n`;
      else if (blocks[i].kind === 'heading' || blocks[i].kind === 'paragraph' || blocks[i].kind === 'bullet'
        || blocks[i].kind === 'meta' || blocks[i].kind === 'todo' || blocks[i].kind === 'code'
        || blocks[i].kind === 'signoff') out += `${blocks[i].text}\n`;
    }
    return out;
  }
}

export interface DesensitizeMappingPair {
  token: string;
  origin: string;
}

export interface DesensitizeOutcome {
  maskedText: string;
  mappings: DesensitizeMappingPair[];
  maskedCount: number;
}

/** 脱敏：按实体长度降序替换，避免短词误伤长词；映射用于本地回填。 */
export class Desensitizer {
  mask(text: string, entities: ExtractedEntity[]): DesensitizeOutcome {
    let masked: string = text;
    const mappings: DesensitizeMappingPair[] = [];
    const sorted: ExtractedEntity[] = entities.slice();
    sorted.sort((a: ExtractedEntity, b: ExtractedEntity) => b.value.length - a.value.length);
    for (let i = 0; i < sorted.length; i++) {
      const pattern: string = sorted[i].placeholder;
      if (masked.indexOf(pattern) >= 0) continue;
      if (sorted[i].value.length === 0) continue;
      const next: string = masked.split(sorted[i].value).join(pattern);
      if (next !== masked) {
        masked = next;
        mappings.push({ token: pattern, origin: sorted[i].value });
      }
    }
    return { maskedText: masked, mappings: mappings, maskedCount: mappings.length };
  }

  restore(text: string, mappings: DesensitizeMappingPair[]): string {
    let out: string = text;
    for (let i = 0; i < mappings.length; i++) {
      out = out.split(mappings[i].token).join(mappings[i].origin);
    }
    return out;
  }
}

/** 端侧公文用语规范化，不产生任何网络请求。 */
export class LocalPolisher {
  private rules: string[][] = [
    ['然后就是', ''],
    ['就是说', ''],
    ['那个', ''],
    ['嗯', ''],
    ['呃', ''],
    ['咱们', '与会人员'],
    ['大家', '各责任单位'],
    ['搞一下', '研究'],
    ['搞', '开展'],
    ['弄一下', '落实'],
    ['看一下', '研究'],
    ['说一下', '说明'],
    ['尽快', '尽快'],
    ['得尽快', '须尽快'],
    ['我们要', '会议明确，要'],
    ['必须得', '必须'],
    ['差不多', '基本'],
    ['回头', '会后']
  ];

  polish(text: string): PolishResult {
    let out: string = text;
    const changes: PolishChange[] = [];
    for (let i = 0; i < this.rules.length; i++) {
      const before: string = this.rules[i][0];
      const after: string = this.rules[i][1];
      if (before !== after && out.indexOf(before) >= 0) {
        out = out.split(before).join(after);
        changes.push({ kind: '用词规范', before: before, after: after.length > 0 ? after : '（删除口语）' });
      }
    }
    const original: string = out;
    out = out.split('，，').join('，');
    out = out.split('。。').join('。');
    out = out.split('；；').join('；');
    out = out.split('?').join('？');
    out = out.split('!').join('！');
    out = out.trim();
    if (out.length > 0 && !out.endsWith('。') && !out.endsWith('！') && !out.endsWith('？')) {
      out += '。';
    }
    if (out !== original) {
      changes.push({ kind: '标点整理', before: '标点与句末', after: '规范为中文句读' });
    }
    return { text: out, changes: changes };
  }

  buildPreview(blocks: DocBlock[], entities: ExtractedEntity[]): PolishPreview {
    const desensitizer: Desensitizer = new Desensitizer();
    const maskResult: DesensitizeOutcome = desensitizer.mask(this.combine(blocks), entities);
    const polishedMasked: PolishResult = this.polish(maskResult.maskedText);
    const restored: string = desensitizer.restore(polishedMasked.text, maskResult.mappings);
    const blockTexts: string[] = [];
    for (let i = 0; i < blocks.length; i++) {
      const kind: string = blocks[i].kind;
      if (kind === 'title' || kind === 'meta' || kind === 'code' || kind === 'todo' || kind === 'signoff' || kind === 'redRule') {
        blockTexts.push(blocks[i].text);
        continue;
      }
      const maskedBlock: DesensitizeOutcome = desensitizer.mask(blocks[i].text, entities);
      const polishedBlock: PolishResult = this.polish(maskedBlock.maskedText);
      blockTexts.push(desensitizer.restore(polishedBlock.text, maskedBlock.mappings));
    }
    const mappingJson: string = JSON.stringify(maskResult.mappings);
    return {
      maskedText: maskResult.maskedText.length > 600 ? `${maskResult.maskedText.substring(0, 600)}…` : maskResult.maskedText,
      restoredText: restored.length > 600 ? `${restored.substring(0, 600)}…` : restored,
      changes: polishedMasked.changes,
      maskedCount: maskResult.maskedCount,
      blockTexts: blockTexts,
      mappingJson: mappingJson
    };
  }

  private combine(blocks: DocBlock[]): string {
    let out: string = '';
    for (let i = 0; i < blocks.length; i++) {
      out += `${blocks[i].text}\n`;
    }
    return out;
  }
}
