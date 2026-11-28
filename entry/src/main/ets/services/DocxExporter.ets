import { util } from '@kit.ArkTS';
import { ActionItem, DocBlock, GeneratedDocument, MeetingRecord } from '../common/Types';
import { Formatters } from '../common/Formatters';

interface ZipItem {
  name: string;
  data: Uint8Array;
}

interface ParagraphStyle {
  align: string;
  size: number;
  bold: boolean;
  eastAsia: string;
  line: number;
  before: number;
  after: number;
  color?: string;
  indent?: number;
}

/**
 * 手写 ZIP（store 模式）把 OOXML 目录结构打成 .docx，避免在端侧引入压缩库。
 * 生成的是标准 WordprocessingML，A4 纸、GB/T 9704 关键版式：
 * 标题方正小标宋（22pt）/ 正文仿宋三号（16pt）/ 黑体一级标题 / 28pt 固定行距。
 */
export class DocxExporter {
  static build(meeting: MeetingRecord, doc: GeneratedDocument, todos: ActionItem[]): ArrayBuffer {
    const items: ZipItem[] = [];
    items.push({ name: '[Content_Types].xml', data: DocxExporter.utf8(DocxExporter.contentTypes()) });
    items.push({ name: '_rels/.rels', data: DocxExporter.utf8(DocxExporter.rootRels()) });
    items.push({ name: 'docProps/core.xml', data: DocxExporter.utf8(DocxExporter.coreProps(doc)) });
    items.push({ name: 'docProps/app.xml', data: DocxExporter.utf8(DocxExporter.appProps()) });
    items.push({ name: 'word/document.xml', data: DocxExporter.utf8(DocxExporter.documentXml(meeting, doc, todos)) });
    items.push({ name: 'word/styles.xml', data: DocxExporter.utf8(DocxExporter.stylesXml()) });
    items.push({ name: 'word/_rels/document.xml.rels', data: DocxExporter.utf8(DocxExporter.documentRels()) });
    return DocxExporter.zip(items);
  }

  private static utf8(text: string): Uint8Array {
    return new util.TextEncoder().encodeInto(text);
  }

  private static contentTypes(): string {
    return `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
<Default Extension="xml" ContentType="application/xml"/>
<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
<Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>
<Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>
<Override PartName="/docProps/app.xml" ContentType="application/vnd.openxmlformats-officedocument.extended-properties+xml"/>
</Types>`;
  }

  private static rootRels(): string {
    return `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>
<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/>
<Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/extended-properties" Target="docProps/app.xml"/>
</Relationships>`;
  }

  private static documentRels(): string {
    return `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>
</Relationships>`;
  }

  private static coreProps(doc: GeneratedDocument): string {
    const now: string = new Date().toISOString();
    return `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties"
 xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:dcterms="http://purl.org/dc/terms/"
 xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
<dc:title>${Formatters.escapeXml(doc.title)}</dc:title>
<dc:creator>密记 MeetScribe</dc:creator>
<cp:lastModifiedBy>密记 MeetScribe</cp:lastModifiedBy>
<dcterms:created xsi:type="dcterms:W3CDTF">${now}</dcterms:created>
<dcterms:modified xsi:type="dcterms:W3CDTF">${now}</dcterms:modified>
</cp:coreProperties>`;
  }

  private static appProps(): string {
    return `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Properties xmlns="http://schemas.openxmlformats.org/officeDocument/2006/extended-properties"
 xmlns:vt="http://schemas.openxmlformats.org/officeDocument/2006/docPropsVTypes">
<Application>密记 MeetScribe</Application>
<AppVersion>1.0</AppVersion>
</Properties>`;
  }

  private static stylesXml(): string {
    return `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
<w:docDefaults>
<w:rPrDefault><w:rPr>
<w:rFonts w:ascii="Times New Roman" w:hAnsi="Times New Roman" w:eastAsia="仿宋_GB2312" w:cs="Times New Roman"/>
<w:sz w:val="32"/><w:szCs w:val="32"/><w:color w:val="000000"/>
</w:rPr></w:rPrDefault>
<w:pPrDefault><w:pPr><w:spacing w:line="560" w:lineRule="exact"/></w:pPr></w:pPrDefault>
</w:docDefaults>
<w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/><w:qFormat/></w:style>
</w:styles>`;
  }

  private static documentXml(meeting: MeetingRecord, doc: GeneratedDocument, todos: ActionItem[]): string {
    let body: string = '';
    for (let i = 0; i < doc.blocks.length; i++) {
      body += DocxExporter.blockXml(doc.blocks[i], todos);
    }
    const sect: string = `<w:sectPr>
<w:pgSz w:w="11906" w:h="16838"/>
<w:pgMar w:top="2098" w:right="1474" w:bottom="1985" w:left="1588" w:header="851" w:footer="992" w:gutter="0"/>
<w:cols w:space="425"/>
<w:docGrid w:type="lines" w:linePitch="312"/>
</w:sectPr>`;
    return `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"
 xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
<w:body>${body}${sect}</w:body></w:document>`;
  }

  private static blockXml(block: DocBlock, todos: ActionItem[]): string {
    if (block.kind === 'redRule') {
      return `<w:p><w:pPr><w:pBdr><w:bottom w:val="single" w:sz="10" w:space="1" w:color="E5484D"/></w:pBdr><w:spacing w:line="120" w:lineRule="exact"/></w:pPr></w:p>`;
    }
    if (block.kind === 'divider') {
      return `<w:p><w:pPr><w:pBdr><w:bottom w:val="single" w:sz="4" w:space="1" w:color="D9D9D9"/></w:pBdr></w:pPr></w:p>`;
    }
    if (block.kind === 'title') {
      return DocxExporter.paragraph(block.text, {
        align: 'center', size: 44, bold: true, eastAsia: '方正小标宋简体', line: 640, before: 120, after: 240
      });
    }
    if (block.kind === 'code') {
      return DocxExporter.paragraph(block.text, {
        align: 'right', size: 32, bold: false, eastAsia: '仿宋_GB2312', line: 560, before: 0, after: 120
      });
    }
    if (block.kind === 'meta') {
      return DocxExporter.paragraph(block.text, {
        align: 'left', size: 32, bold: false, eastAsia: '仿宋_GB2312', line: 560, before: 0, after: 0, color: '646A73', indent: 0
      });
    }
    if (block.kind === 'heading') {
      return DocxExporter.paragraph(block.text, {
        align: 'left', size: 32, bold: true, eastAsia: '黑体', line: 560, before: 180, after: 60, indent: 0
      });
    }
    if (block.kind === 'bullet') {
      return DocxExporter.paragraph(`• ${block.text}`, {
        align: 'left', size: 32, bold: false, eastAsia: '仿宋_GB2312', line: 560, before: 0, after: 0, indent: 320
      });
    }
    if (block.kind === 'todo') {
      let done: boolean = false;
      for (let i = 0; i < todos.length; i++) {
        if (todos[i].id === block.todoId) done = todos[i].completed;
      }
      const mark: string = done ? '☑' : '□';
      return DocxExporter.paragraph(`${mark} ${block.text}`, {
        align: 'left', size: 32, bold: false, eastAsia: '仿宋_GB2312', line: 560, before: 0, after: 0, indent: 0
      });
    }
    if (block.kind === 'signoff') {
      const lines: string[] = block.text.split('\n');
      let xml: string = '';
      for (let i = 0; i < lines.length; i++) {
        xml += DocxExporter.paragraph(lines[i], {
          align: 'right', size: 32, bold: false, eastAsia: '仿宋_GB2312', line: 560, before: i === 0 ? 360 : 0, after: 0, indent: 0
        });
      }
      return xml;
    }
    return DocxExporter.paragraph(block.text, {
      align: 'left', size: 32, bold: false, eastAsia: '仿宋_GB2312', line: 560, before: 0, after: 0, indent: 640
    });
  }

  private static paragraph(text: string, style: ParagraphStyle): string {
    const color: string = style.color ? style.color : '000000';
    const indent: number = style.indent !== undefined ? style.indent : 0;
    const spacing: string = `<w:spacing w:before="${style.before}" w:after="${style.after}" w:line="${style.line}" w:lineRule="exact"/>`;
    const ind: string = indent > 0 ? `<w:ind w:firstLine="${indent}"/>` : '';
    const runProps: string = `<w:rPr><w:rFonts w:ascii="Times New Roman" w:hAnsi="Times New Roman" w:eastAsia="${style.eastAsia}"/>${style.bold ? '<w:b/><w:bCs/>' : ''}<w:color w:val="${color}"/><w:sz w:val="${style.size}"/><w:szCs w:val="${style.size}"/></w:rPr>`;
    return `<w:p><w:pPr>${spacing}${ind}<w:jc w:val="${style.align}"/></w:pPr><w:r>${runProps}<w:t xml:space="preserve">${Formatters.escapeXml(text)}</w:t></w:r></w:p>`;
  }

  // ---------------------------------------------------------------------------
  // Minimal ZIP (stored, UTF-8 names). OOXML does not require deflate.
  // ---------------------------------------------------------------------------

  private static zip(items: ZipItem[]): ArrayBuffer {
    const localParts: Uint8Array[] = [];
    const centralParts: Uint8Array[] = [];
    let offset: number = 0;
    const dosTime: number = DocxExporter.dosTime();
    const dosDate: number = DocxExporter.dosDate();
    for (let i = 0; i < items.length; i++) {
      const nameBytes: Uint8Array = DocxExporter.utf8(items[i].name);
      const crc: number = DocxExporter.crc32(items[i].data);
      const local: Uint8Array = new Uint8Array(30 + nameBytes.length + items[i].data.length);
      DocxExporter.putU32(local, 0, 0x04034b50);
      DocxExporter.putU16(local, 4, 20);
      DocxExporter.putU16(local, 6, 0x0800);
      DocxExporter.putU16(local, 8, 0);
      DocxExporter.putU16(local, 10, dosTime);
      DocxExporter.putU16(local, 12, dosDate);
      DocxExporter.putU32(local, 14, crc);
      DocxExporter.putU32(local, 18, items[i].data.length);
      DocxExporter.putU32(local, 22, items[i].data.length);
      DocxExporter.putU16(local, 26, nameBytes.length);
      DocxExporter.putU16(local, 28, 0);
      local.set(nameBytes, 30);
      local.set(items[i].data, 30 + nameBytes.length);
      localParts.push(local);

      const central: Uint8Array = new Uint8Array(46 + nameBytes.length);
      DocxExporter.putU32(central, 0, 0x02014b50);
      DocxExporter.putU16(central, 4, 20);
      DocxExporter.putU16(central, 6, 20);
      DocxExporter.putU16(central, 8, 0x0800);
      DocxExporter.putU16(central, 10, 0);
      DocxExporter.putU16(central, 12, dosTime);
      DocxExporter.putU16(central, 14, dosDate);
      DocxExporter.putU32(central, 16, crc);
      DocxExporter.putU32(central, 20, items[i].data.length);
      DocxExporter.putU32(central, 24, items[i].data.length);
      DocxExporter.putU16(central, 28, nameBytes.length);
      DocxExporter.putU16(central, 30, 0);
      DocxExporter.putU16(central, 32, 0);
      DocxExporter.putU16(central, 34, 0);
      DocxExporter.putU16(central, 36, 0);
      DocxExporter.putU32(central, 38, 0);
      DocxExporter.putU32(central, 42, offset);
      central.set(nameBytes, 46);
      centralParts.push(central);
      offset += local.length;
    }
    let centralSize: number = 0;
    for (let i = 0; i < centralParts.length; i++) centralSize += centralParts[i].length;
    const end: Uint8Array = new Uint8Array(22);
    DocxExporter.putU32(end, 0, 0x06054b50);
    DocxExporter.putU16(end, 4, 0);
    DocxExporter.putU16(end, 6, 0);
    DocxExporter.putU16(end, 8, items.length);
    DocxExporter.putU16(end, 10, items.length);
    DocxExporter.putU32(end, 12, centralSize);
    DocxExporter.putU32(end, 16, offset);
    DocxExporter.putU16(end, 20, 0);

    const total: number = offset + centralSize + end.length;
    const out: Uint8Array = new Uint8Array(total);
    let pos: number = 0;
    for (let i = 0; i < localParts.length; i++) {
      out.set(localParts[i], pos);
      pos += localParts[i].length;
    }
    for (let i = 0; i < centralParts.length; i++) {
      out.set(centralParts[i], pos);
      pos += centralParts[i].length;
    }
    out.set(end, pos);
    return out.buffer as ArrayBuffer;
  }

  private static crcTable: number[] | null = null;

  private static crc32(data: Uint8Array): number {
    let table: number[] | null = DocxExporter.crcTable;
    if (!table) {
      const built: number[] = [];
      for (let n = 0; n < 256; n++) {
        let c: number = n;
        for (let k = 0; k < 8; k++) {
          c = (c & 1) ? (0xEDB88320 ^ (c >>> 1)) : (c >>> 1);
        }
        built.push(c >>> 0);
      }
      table = built;
      DocxExporter.crcTable = built;
    }
    let crc: number = 0xFFFFFFFF;
    for (let i = 0; i < data.length; i++) {
      crc = (table[(crc ^ data[i]) & 0xFF] ^ (crc >>> 8)) >>> 0;
    }
    return (crc ^ 0xFFFFFFFF) >>> 0;
  }

  private static dosTime(): number {
    const d: Date = new Date();
    return (d.getHours() << 11) | (d.getMinutes() << 5) | Math.floor(d.getSeconds() / 2);
  }

  private static dosDate(): number {
    const d: Date = new Date();
    return ((d.getFullYear() - 1980) << 9) | ((d.getMonth() + 1) << 5) | d.getDate();
  }

  private static putU16(target: Uint8Array, offset: number, value: number): void {
    target[offset] = value & 0xFF;
    target[offset + 1] = (value >> 8) & 0xFF;
  }

  private static putU32(target: Uint8Array, offset: number, value: number): void {
    target[offset] = value & 0xFF;
    target[offset + 1] = (value >>> 8) & 0xFF;
    target[offset + 2] = (value >>> 16) & 0xFF;
    target[offset + 3] = (value >>> 24) & 0xFF;
  }
}
