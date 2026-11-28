import { util } from '@kit.ArkTS';
import { ActionItem, DocBlock, GeneratedDocument } from '../common/Types';

const PAGE_W: number = 595;
const PAGE_H: number = 842;
const MARGIN_L: number = 79;
const MARGIN_R: number = 73;
const MARGIN_T: number = 105;
const MARGIN_B: number = 95;
const BODY: number = 16;
const LINE: number = 28;

/**
 * 生成标准 PDF（A4，STSong-Light / UniGB-UCS2-H 中文字体，不内嵌字体）。
 *
 * 使用 Type0 + CIDFontType0 的预置 Adobe 中文字体名，阅读器会用本机宋体替代；
 * 文本按 UTF-16BE 十六进制写入内容流，因此中文不会乱码，也不依赖网络字体。
 */
export class PdfExporter {
  static build(doc: GeneratedDocument, todos: ActionItem[], watermark: boolean): ArrayBuffer {
    const builder: PdfBuilder = new PdfBuilder(watermark);
    for (let i = 0; i < doc.blocks.length; i++) {
      builder.addBlock(doc.blocks[i], todos);
    }
    return builder.finish();
  }
}

class PdfBuilder {
  private pages: string[] = [];
  private current: string = '';
  private y: number = PAGE_H - MARGIN_T;
  private watermark: boolean = false;

  constructor(watermark: boolean) {
    this.watermark = watermark;
  }

  private watermarkContent(): string {
    if (!this.watermark) return '';
    return `BT\n0.93 0.93 0.93 rg\n/F1 34 Tf\n0.707 0.707 -0.707 0.707 120 300 Tm\n<${this.hex('密记免费版 · 升级 Pro 去水印')}> Tj\nET\n`;
  }

  addBlock(block: DocBlock, todos: ActionItem[]): void {
    if (block.kind === 'title') {
      this.wrapText(block.text, 22, 'center', 0);
      this.y -= 18;
    } else if (block.kind === 'code') {
      this.ensure(24);
      this.drawLine(block.text, 14, 'right', 0, 0);
      this.y -= 10;
    } else if (block.kind === 'redRule') {
      this.ensure(20);
      this.current += `0.898 0.282 0.302 RG 1 w ${MARGIN_L} ${this.y.toFixed(1)} m ${PAGE_W - MARGIN_R} ${this.y.toFixed(1)} l S\n`;
      this.y -= 14;
    } else if (block.kind === 'divider') {
      this.ensure(16);
      this.current += `0.85 0.85 0.85 RG 0.5 w ${MARGIN_L} ${this.y.toFixed(1)} m ${PAGE_W - MARGIN_R} ${this.y.toFixed(1)} l S\n`;
      this.y -= 12;
    } else if (block.kind === 'meta') {
      this.drawLine(block.text, 12, 'left', 0, 0.39);
      this.y -= 20;
    } else if (block.kind === 'heading') {
      this.ensure(40);
      this.y -= 10;
      this.drawLine(block.text, 16, 'left', 0, 0);
      this.y -= 8;
    } else if (block.kind === 'bullet') {
      this.wrapText(`• ${block.text}`, BODY, 'left', 16);
    } else if (block.kind === 'todo') {
      let done: boolean = false;
      for (let i = 0; i < todos.length; i++) {
        if (todos[i].id === block.todoId) done = todos[i].completed;
      }
      this.wrapText(`${done ? '☑' : '□'} ${block.text}`, BODY, 'left', 0);
    } else if (block.kind === 'signoff') {
      const lines: string[] = block.text.split('\n');
      this.y -= 16;
      for (let i = 0; i < lines.length; i++) {
        this.ensure(LINE);
        this.drawLine(lines[i], BODY, 'right', 0, 0);
        this.y -= LINE;
      }
    } else {
      this.wrapText(block.text, BODY, 'left', 32);
    }
  }

  private ensure(height: number): void {
    if (this.y - height < MARGIN_B) {
      this.pages.push(this.current);
      this.current = '';
      this.y = PAGE_H - MARGIN_T;
    }
  }

  private wrapText(text: string, size: number, align: string, indent: number): void {
    const maxWidth: number = PAGE_W - MARGIN_L - MARGIN_R;
    const lines: string[] = this.wrap(text, size, maxWidth, indent);
    for (let i = 0; i < lines.length; i++) {
      this.ensure(size + 8);
      this.drawLine(lines[i], size, align, i === 0 ? indent : indent, 0);
      this.y -= size + (LINE - BODY);
    }
  }

  private wrap(text: string, size: number, maxWidth: number, indent: number): string[] {
    const clean: string = text.split('\n').join(' ');
    if (clean.length === 0) return [''];
    const lines: string[] = [];
    let line: string = '';
    let width: number = indent;
    for (let i = 0; i < clean.length; i++) {
      const ch: string = clean.charAt(i);
      const w: number = this.charWidth(ch, size);
      if (width + w > maxWidth && line.length > 0) {
        lines.push(line);
        line = '';
        width = 0;
      }
      line += ch;
      width += w;
    }
    if (line.length > 0) lines.push(line);
    return lines;
  }

  private drawLine(text: string, size: number, align: string, indent: number, gray: number): void {
    if (text.length === 0) return;
    const width: number = this.measure(text, size);
    let x: number = MARGIN_L + indent;
    if (align === 'center') x = (PAGE_W - width) / 2;
    else if (align === 'right') x = PAGE_W - MARGIN_R - width;
    const color: string = gray > 0 ? `${gray} ${gray} ${gray} rg` : '0 0 0 rg';
    this.current += `BT\n${color}\n/F1 ${size} Tf\n1 0 0 1 ${x.toFixed(1)} ${this.y.toFixed(1)} Tm\n<${this.hex(text)}> Tj\nET\n`;
  }

  private measure(text: string, size: number): number {
    let width: number = 0;
    for (let i = 0; i < text.length; i++) {
      width += this.charWidth(text.charAt(i), size);
    }
    return width;
  }

  private charWidth(ch: string, size: number): number {
    const code: number = ch.charCodeAt(0);
    if (code > 0x2E80) return size;
    if (ch === ' ') return size * 0.25;
    if (ch === '\t') return size * 0.5;
    return size * 0.52;
  }

  private hex(text: string): string {
    let out: string = '';
    for (let i = 0; i < text.length; i++) {
      const code: number = text.charCodeAt(i);
      const hi: string = (code >> 8).toString(16).toUpperCase();
      const lo: string = (code & 0xFF).toString(16).toUpperCase();
      out += `${hi.length < 2 ? '0' : ''}${hi}${lo.length < 2 ? '0' : ''}${lo}`;
    }
    return out;
  }

  finish(): ArrayBuffer {
    this.pages.push(this.current);
    if (this.pages.length === 0) this.pages.push('');
    const pageCount: number = this.pages.length;
    const pageObjIds: number[] = [];
    const contentObjIds: number[] = [];
    for (let i = 0; i < pageCount; i++) {
      pageObjIds.push(10 + i * 2);
      contentObjIds.push(11 + i * 2);
    }

    let pdf: string = '%PDF-1.4\n%MeetScribe\n';
    const offsets: number[] = [];
    const objects: string[] = [];

    objects[1] = '<< /Type /Catalog /Pages 2 0 R >>';
    let kids: string = '';
    for (let i = 0; i < pageObjIds.length; i++) {
      kids += `${pageObjIds[i]} 0 R `;
    }
    objects[2] = `<< /Type /Pages /Kids [ ${kids}] /Count ${pageCount} >>`;
    objects[3] = '<< /Type /Font /Subtype /Type0 /BaseFont /STSong-Light /Encoding /UniGB-UCS2-H /DescendantFonts [ 4 0 R ] >>';
    objects[4] = '<< /Type /Font /Subtype /CIDFontType0 /BaseFont /STSong-Light /CIDSystemInfo << /Registry (Adobe) /Ordering (GB1) /Supplement 2 >> /FontDescriptor 5 0 R /DW 1000 >>';
    objects[5] = '<< /Type /FontDescriptor /FontName /STSong-Light /Flags 6 /FontBBox [ -25 -254 1000 880 ] /ItalicAngle 0 /Ascent 880 /Descent -120 /CapHeight 880 /StemV 93 >>';

    for (let i = 0; i < pageCount; i++) {
      const footer: string = `BT\n0.55 0.55 0.55 rg\n/F1 9 Tf\n1 0 0 1 ${(PAGE_W / 2 - 12).toFixed(1)} 45 Tm\n<${this.hex(`— ${i + 1} —`)}> Tj\nET\n`;
      const content: string = this.pages[i] + this.watermarkContent() + footer;
      objects[contentObjIds[i]] = `<< /Length ${content.length} >>\nstream\n${content}endstream`;
      objects[pageObjIds[i]] = `<< /Type /Page /Parent 2 0 R /MediaBox [ 0 0 ${PAGE_W} ${PAGE_H} ] /Resources << /Font << /F1 3 0 R >> >> /Contents ${contentObjIds[i]} 0 R >>`;
    }

    for (let id = 1; id < objects.length; id++) {
      if (!objects[id]) continue;
      offsets[id] = pdf.length;
      pdf += `${id} 0 obj\n${objects[id]}\nendobj\n`;
    }
    const xrefOffset: number = pdf.length;
    const maxObj: number = objects.length;
    pdf += `xref\n0 ${maxObj}\n`;
    pdf += '0000000000 65535 f \n';
    for (let id = 1; id < maxObj; id++) {
      const off: number = offsets[id] ? offsets[id] : 0;
      let offText: string = `${off}`;
      while (offText.length < 10) offText = `0${offText}`;
      pdf += `${offText} 00000 ${objects[id] ? 'n' : 'f'} \n`;
    }
    pdf += `trailer\n<< /Size ${maxObj} /Root 1 0 R >>\nstartxref\n${xrefOffset}\n%%EOF\n`;
    return new util.TextEncoder().encodeInto(pdf).buffer as ArrayBuffer;
  }
}
