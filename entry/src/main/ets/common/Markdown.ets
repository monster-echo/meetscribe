export type MdKind = 'h1' | 'h2' | 'h3' | 'bullet' | 'paragraph' | 'blank';

export interface MdBlock {
  kind: MdKind;
  text: string;
}

/** 协议正文只用到标题、列表、段落三种语法，自己解析比引第三方库可控。 */
export class MarkdownLite {
  static parse(markdown: string): MdBlock[] {
    const lines: string[] = markdown.split('\n');
    const blocks: MdBlock[] = [];
    for (let i = 0; i < lines.length; i++) {
      const raw: string = lines[i];
      const line: string = raw.trim();
      if (line.length === 0) {
        blocks.push({ kind: 'blank', text: '' });
      } else if (line.startsWith('### ')) {
        blocks.push({ kind: 'h3', text: line.substring(4) });
      } else if (line.startsWith('## ')) {
        blocks.push({ kind: 'h2', text: line.substring(3) });
      } else if (line.startsWith('# ')) {
        blocks.push({ kind: 'h1', text: line.substring(2) });
      } else if (line.startsWith('- ') || line.startsWith('* ')) {
        blocks.push({ kind: 'bullet', text: line.substring(2) });
      } else if (line.startsWith('> ')) {
        blocks.push({ kind: 'paragraph', text: line.substring(2) });
      } else {
        blocks.push({ kind: 'paragraph', text: line });
      }
    }
    return blocks;
  }
}
