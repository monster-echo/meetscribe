/** 时间、时长、文件名等展示格式统一收口，避免各页面各写一套。 */
export class Formatters {
  static pad2(value: number): string {
    return value < 10 ? `0${value}` : `${value}`;
  }

  static formatHMS(ms: number): string {
    const total: number = Math.max(0, Math.floor(ms / 1000));
    const h: number = Math.floor(total / 3600);
    const m: number = Math.floor((total % 3600) / 60);
    const s: number = total % 60;
    return `${Formatters.pad2(h)}:${Formatters.pad2(m)}:${Formatters.pad2(s)}`;
  }

  static formatMS(ms: number): string {
    const total: number = Math.max(0, Math.floor(ms / 1000));
    const m: number = Math.floor(total / 60);
    const s: number = total % 60;
    return `${Formatters.pad2(m)}:${Formatters.pad2(s)}`;
  }

  static formatDuration(ms: number): string {
    return Formatters.formatMS(ms);
  }

  static formatDateCN(ts: number): string {
    const d: Date = new Date(ts);
    return `${d.getFullYear()}年${d.getMonth() + 1}月${d.getDate()}日`;
  }

  static formatDateShort(ts: number): string {
    const d: Date = new Date(ts);
    return `${Formatters.pad2(d.getMonth() + 1)}-${Formatters.pad2(d.getDate())}`;
  }

  static formatDateTimeCN(ts: number): string {
    const d: Date = new Date(ts);
    return `${Formatters.formatDateCN(ts)} ${Formatters.pad2(d.getHours())}:${Formatters.pad2(d.getMinutes())}`;
  }

  static weekdayCN(ts: number): string {
    const names: string[] = ['日', '一', '二', '三', '四', '五', '六'];
    return `星期${names[new Date(ts).getDay()]}`;
  }

  static isSameDay(a: number, b: number): boolean {
    const da: Date = new Date(a);
    const db: Date = new Date(b);
    return da.getFullYear() === db.getFullYear()
      && da.getMonth() === db.getMonth()
      && da.getDate() === db.getDate();
  }

  /** 列表时间：今天 14:00 / 昨天 / 11-26。 */
  static formatMeetingTime(ts: number): string {
    const now: number = Date.now();
    const d: Date = new Date(ts);
    if (Formatters.isSameDay(ts, now)) {
      return `${Formatters.pad2(d.getHours())}:${Formatters.pad2(d.getMinutes())}`;
    }
    const yesterday: number = now - 24 * 60 * 60 * 1000;
    if (Formatters.isSameDay(ts, yesterday)) {
      return '昨天';
    }
    return Formatters.formatDateShort(ts);
  }

  static monthKey(ts: number): string {
    const d: Date = new Date(ts);
    return `${d.getFullYear()}-${Formatters.pad2(d.getMonth() + 1)}`;
  }

  static defaultMeetingTitle(ts: number): string {
    const d: Date = new Date(ts);
    return `会议记录 ${Formatters.pad2(d.getMonth() + 1)}-${Formatters.pad2(d.getDate())} ${Formatters.pad2(d.getHours())}:${Formatters.pad2(d.getMinutes())}`;
  }

  static docCode(meetingId: string, ts: number): string {
    const d: Date = new Date(ts);
    let seed: number = 0;
    for (let i = 0; i < meetingId.length; i++) {
      seed = (seed * 31 + meetingId.charCodeAt(i)) % 997;
    }
    return `密纪〔${d.getFullYear()}〕${seed + 1}号`;
  }

  static truncate(text: string, limit: number): string {
    if (text.length <= limit) return text;
    return `${text.substring(0, limit)}…`;
  }

  static sanitizeFileName(name: string): string {
    let result: string = name.trim();
    const illegal: string[] = ['/', '\\', ':', '*', '?', '"', '<', '>', '|', '\n', '\r'];
    for (let i = 0; i < illegal.length; i++) {
      result = result.split(illegal[i]).join('');
    }
    if (result.length === 0) result = '密记文稿';
    return result.length > 60 ? result.substring(0, 60) : result;
  }

  static formatBytes(bytes: number): string {
    if (bytes < 1024) return `${bytes} B`;
    if (bytes < 1024 * 1024) return `${(bytes / 1024).toFixed(1)} KB`;
    return `${(bytes / 1024 / 1024).toFixed(1)} MB`;
  }

  static escapeXml(text: string): string {
    let out: string = text;
    out = out.split('&').join('&amp;');
    out = out.split('<').join('&lt;');
    out = out.split('>').join('&gt;');
    out = out.split('"').join('&quot;');
    out = out.split("'").join('&apos;');
    return out;
  }

  static plainTextOf(htmlLike: string): string {
    let out: string = htmlLike;
    const tags: string[] = ['<span class="entity-mark">', '</span>', '<br>', '<br/>'];
    for (let i = 0; i < tags.length; i++) {
      out = out.split(tags[i]).join('');
    }
    return out;
  }
}
