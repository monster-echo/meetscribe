import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { CryptoVault } from './CryptoVault';

/**
 * 本地加密备份：明文 JSON 由 HUKS 短信封包后再落盘为 .msbak。
 * 备份包含会议、转写、说话人、待办、实体与公文，恢复在同一设备/同一应用密钥下进行。
 */
export class BackupService {
  static async write(context: common.UIAbilityContext, json: string): Promise<string> {
    const encrypted: string = await CryptoVault.encrypt(json);
    const path: string = `${context.filesDir}/meetscribe_backup_${Date.now()}.msbak`;
    const text: string = `MEETSCRIBE_BACKUP_V1\n${encrypted}\n`;
    const bytes: Uint8Array = new util.TextEncoder().encodeInto(text);
    const file = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
    try {
      fs.writeSync(file.fd, bytes.buffer as ArrayBuffer);
    } finally {
      fs.closeSync(file);
    }
    return path;
  }

  static async read(path: string): Promise<string> {
    const file = fs.openSync(path, fs.OpenMode.READ_ONLY);
    try {
      const size: number = fs.statSync(file.fd).size;
      const buffer: ArrayBuffer = new ArrayBuffer(size);
      let read: number = 0;
      while (read < size) {
        const n: number = fs.readSync(file.fd, buffer, { offset: read, length: size - read });
        if (n <= 0) break;
        read += n;
      }
      const text: string = util.TextDecoder.create('utf-8').decodeToString(new Uint8Array(buffer, 0, read));
      const lines: string[] = text.split('\n');
      if (lines.length < 2 || lines[0].trim() !== 'MEETSCRIBE_BACKUP_V1') return '';
      return CryptoVault.decrypt(lines[1].trim());
    } finally {
      fs.closeSync(file);
    }
  }
}
