import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { fileIo as fs, fileUri, picker } from '@kit.CoreFileKit';
import { systemShare } from '@kit.ShareKit';
import { promptAction } from '@kit.ArkUI';
import { ActionItem, GeneratedDocument, MeetingRecord, SpeakerProfile, TranscriptSegment } from '../common/Types';
import { Formatters } from '../common/Formatters';
import { DocxExporter } from './DocxExporter';
import { PdfExporter } from './PdfExporter';

export type ExportFormat = 'docx' | 'pdf' | 'txt';

export interface ExportResult {
  success: boolean;
  path: string;
  message: string;
}

/** 导出与系统分享：文件先落到沙箱 exports，再交给分享面板或文件选择器。 */
export class ExportService {
  private static dir(context: common.UIAbilityContext): string {
    const dir: string = `${context.filesDir}/exports`;
    if (!fs.accessSync(dir)) fs.mkdirSync(dir, true);
    return dir;
  }

  private static safeName(meeting: MeetingRecord, ext: string): string {
    const base: string = Formatters.sanitizeFileName(meeting.title);
    return `${base}_${Formatters.formatDateShort(Date.now())}.${ext}`;
  }

  private static write(path: string, bytes: Uint8Array): void {
    const file = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
    try {
      fs.writeSync(file.fd, bytes.buffer as ArrayBuffer);
    } finally {
      fs.closeSync(file);
    }
  }

  static buildText(meeting: MeetingRecord, doc: GeneratedDocument, segments: TranscriptSegment[],
    speakers: SpeakerProfile[]): string {
    let out: string = `${doc.title}\n`;
    out += `${Formatters.formatDateTimeCN(meeting.createdAt)}\n\n`;
    out += `${doc.plainText}\n`;
    out += '————————————————————\n转写原文（时间轴）\n';
    for (let i = 0; i < segments.length; i++) {
      let label: string = '发言人';
      for (let s = 0; s < speakers.length; s++) {
        if (speakers[s].id === segments[i].speakerId) label = speakers[s].label;
      }
      out += `[${Formatters.formatMS(segments[i].startMs)}] ${label}：${segments[i].text}\n`;
    }
    out += `\n由密记 MeetScribe 端侧生成 · ${Formatters.formatDateTimeCN(Date.now())}\n`;
    return out;
  }

  static async export(context: common.UIAbilityContext, meeting: MeetingRecord, doc: GeneratedDocument,
    todos: ActionItem[], segments: TranscriptSegment[], speakers: SpeakerProfile[],
    format: ExportFormat, watermark: boolean = false): Promise<ExportResult> {
    try {
      const dir: string = ExportService.dir(context);
      const name: string = ExportService.safeName(meeting, format);
      const path: string = `${dir}/${name}`;
      if (format === 'docx') {
        const bytes: ArrayBuffer = DocxExporter.build(meeting, doc, todos);
        ExportService.write(path, new Uint8Array(bytes));
      } else if (format === 'pdf') {
        const bytes: ArrayBuffer = PdfExporter.build(doc, todos, watermark);
        ExportService.write(path, new Uint8Array(bytes));
      } else {
        ExportService.write(path, new util.TextEncoder().encodeInto(ExportService.buildText(meeting, doc, segments, speakers)));
      }
      return { success: true, path: path, message: '已生成文件' };
    } catch (e) {
      return { success: false, path: '', message: `导出失败：${e}` };
    }
  }

  static utdOf(format: ExportFormat): string {
    if (format === 'docx') return 'org.openxmlformats.wordprocessingml.document';
    if (format === 'pdf') return 'com.adobe.pdf';
    return 'general.plain-text';
  }

  static async share(context: common.UIAbilityContext, path: string, format: ExportFormat, title: string): Promise<boolean> {
    return ExportService.shareRaw(context, path, ExportService.utdOf(format), title);
  }

  static async shareRaw(context: common.UIAbilityContext, path: string, utd: string, title: string): Promise<boolean> {
    try {
      const record: systemShare.SharedRecord = {
        utd: utd,
        uri: fileUri.getUriFromPath(path),
        title: title
      };
      const data = new systemShare.SharedData(record);
      await new systemShare.ShareController(data).show(context, {
        selectionMode: systemShare.SelectionMode.SINGLE
      });
      return true;
    } catch (e) {
      promptAction.showToast({ message: '当前设备无法拉起系统分享' });
      return false;
    }
  }

  static async saveAs(context: common.UIAbilityContext, path: string, suggestedName: string): Promise<boolean> {
    try {
      const documentPicker = new picker.DocumentViewPicker(context);
      const options: picker.DocumentSaveOptions = new picker.DocumentSaveOptions();
      options.newFileNames = [suggestedName];
      const uris: string[] = await documentPicker.save(options);
      if (uris.length === 0) return false;
      const target = fs.openSync(uris[0], fs.OpenMode.WRITE_ONLY | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
      try {
        const source = fs.openSync(path, fs.OpenMode.READ_ONLY);
        try {
          const size: number = fs.statSync(source.fd).size;
          const buffer: ArrayBuffer = new ArrayBuffer(size);
          let read: number = 0;
          while (read < size) {
            const n: number = fs.readSync(source.fd, buffer, { offset: read, length: size - read });
            if (n <= 0) break;
            read += n;
          }
          fs.writeSync(target.fd, buffer, { length: read });
        } finally {
          fs.closeSync(source);
        }
      } finally {
        fs.closeSync(target);
      }
      promptAction.showToast({ message: '已保存到你选择的位置' });
      return true;
    } catch (_e) {
      promptAction.showToast({ message: '保存已取消或当前设备不支持文件选择' });
      return false;
    }
  }

  static fileName(meeting: MeetingRecord, format: ExportFormat): string {
    return ExportService.safeName(meeting, format);
  }
}
