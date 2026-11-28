import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { huks } from '@kit.UniversalKeystoreKit';
import { AppConstants } from '../common/Constants';
import { AudioManifest, MeetingStatus, RecordingSnapshot } from '../common/Types';

const KEY_ALIAS: string = 'meetscribe_audio_aes256_v1';
const MAGIC: string = 'MSV1';
const NONCE_BYTES: number = 12;
const GCM_TAG_BYTES: number = 16;
const HEADER_BYTES: number = 16;
const AAD_TEXT: string = 'MeetScribeAudioV1';
const LOG_TAG: string = 'MeetScribeAudioVault';

/**
 * 音频分片仓库。
 *
 * - 每 10 秒一个 PCM 分片，HUKS AES-256-GCM 加密后落盘；
 * - manifest.json 记录分片数与录音状态，崩溃后可恢复；
 * - 回听/导出时按需解密拼装为 16k/16bit/单声道 WAV，缓存到 cacheDir。
 *
 * HUKS 在极少数模拟器环境不可用时，该分片退化为明文 .pcm，播放链路仍可工作；
 * manifest 的 encrypted 仅作展示，真实格式由每片文件头 MSV1 判断。
 */
export class AudioVault {
  private static keyReady: boolean = false;
  private static keyBroken: boolean = false;

  private static root(context: common.UIAbilityContext): string {
    return `${context.filesDir}/${AppConstants.VAULT_DIR}`;
  }

  static sessionDir(context: common.UIAbilityContext, meetingId: string): string {
    return `${AudioVault.root(context)}/${meetingId}`;
  }

  private static manifestPath(context: common.UIAbilityContext, meetingId: string): string {
    return `${AudioVault.sessionDir(context, meetingId)}/manifest.json`;
  }

  private static async ensureKey(): Promise<boolean> {
    if (AudioVault.keyBroken) return false;
    if (AudioVault.keyReady) return true;
    try {
      const exists: boolean = await huks.isKeyItemExist(KEY_ALIAS, { properties: [] }).catch(() => false);
      if (!exists) {
        const properties: huks.HuksParam[] = [
          { tag: huks.HuksTag.HUKS_TAG_ALGORITHM, value: huks.HuksKeyAlg.HUKS_ALG_AES },
          { tag: huks.HuksTag.HUKS_TAG_KEY_SIZE, value: huks.HuksKeySize.HUKS_AES_KEY_SIZE_256 },
          {
            tag: huks.HuksTag.HUKS_TAG_PURPOSE,
            value: huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_ENCRYPT | huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_DECRYPT
          },
          { tag: huks.HuksTag.HUKS_TAG_BLOCK_MODE, value: huks.HuksCipherMode.HUKS_MODE_GCM },
          { tag: huks.HuksTag.HUKS_TAG_PADDING, value: huks.HuksKeyPadding.HUKS_PADDING_NONE }
        ];
        await huks.generateKeyItem(KEY_ALIAS, { properties });
      }
      AudioVault.keyReady = true;
      return true;
    } catch (e) {
      hilog.warn(0x0000, LOG_TAG, 'HUKS key unavailable: %{public}s', `${e}`);
      AudioVault.keyBroken = true;
      return false;
    }
  }

  private static nonce(): Uint8Array {
    const out: Uint8Array = new Uint8Array(NONCE_BYTES);
    for (let i = 0; i < NONCE_BYTES; i++) {
      out[i] = Math.floor(Math.random() * 256);
    }
    return out;
  }

  private static async encryptBytes(plain: Uint8Array): Promise<Uint8Array | null> {
    if (!await AudioVault.ensureKey()) return null;
    try {
      const nonce: Uint8Array = AudioVault.nonce();
      const properties: huks.HuksParam[] = [
        { tag: huks.HuksTag.HUKS_TAG_ALGORITHM, value: huks.HuksKeyAlg.HUKS_ALG_AES },
        { tag: huks.HuksTag.HUKS_TAG_PURPOSE, value: huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_ENCRYPT },
        { tag: huks.HuksTag.HUKS_TAG_KEY_SIZE, value: huks.HuksKeySize.HUKS_AES_KEY_SIZE_256 },
        { tag: huks.HuksTag.HUKS_TAG_BLOCK_MODE, value: huks.HuksCipherMode.HUKS_MODE_GCM },
        { tag: huks.HuksTag.HUKS_TAG_PADDING, value: huks.HuksKeyPadding.HUKS_PADDING_NONE },
        { tag: huks.HuksTag.HUKS_TAG_NONCE, value: nonce },
        { tag: huks.HuksTag.HUKS_TAG_ASSOCIATED_DATA, value: AudioVault.textBytes(AAD_TEXT) }
      ];
      const session = await huks.initSession(KEY_ALIAS, { properties });
      const result = await huks.finishSession(session.handle, { properties, inData: plain });
      if (!result.outData) return null;
      const cipher: Uint8Array = new Uint8Array(result.outData);
      const frame: Uint8Array = new Uint8Array(HEADER_BYTES + cipher.length);
      const magic: Uint8Array = AudioVault.textBytes(MAGIC);
      frame.set(magic, 0);
      frame.set(nonce, 4);
      frame.set(cipher, HEADER_BYTES);
      return frame;
    } catch (e) {
      hilog.warn(0x0000, LOG_TAG, 'chunk encrypt failed: %{public}s', `${e}`);
      return null;
    }
  }

  private static async decryptBytes(fileBytes: Uint8Array): Promise<Uint8Array | null> {
    if (!await AudioVault.ensureKey()) return null;
    try {
      const nonce: Uint8Array = fileBytes.slice(4, HEADER_BYTES);
      const cipher: Uint8Array = fileBytes.slice(HEADER_BYTES);
      if (cipher.length < GCM_TAG_BYTES) return null;
      const data: Uint8Array = cipher.slice(0, cipher.length - GCM_TAG_BYTES);
      const tag: Uint8Array = cipher.slice(cipher.length - GCM_TAG_BYTES);
      const properties: huks.HuksParam[] = [
        { tag: huks.HuksTag.HUKS_TAG_ALGORITHM, value: huks.HuksKeyAlg.HUKS_ALG_AES },
        { tag: huks.HuksTag.HUKS_TAG_PURPOSE, value: huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_DECRYPT },
        { tag: huks.HuksTag.HUKS_TAG_KEY_SIZE, value: huks.HuksKeySize.HUKS_AES_KEY_SIZE_256 },
        { tag: huks.HuksTag.HUKS_TAG_BLOCK_MODE, value: huks.HuksCipherMode.HUKS_MODE_GCM },
        { tag: huks.HuksTag.HUKS_TAG_PADDING, value: huks.HuksKeyPadding.HUKS_PADDING_NONE },
        { tag: huks.HuksTag.HUKS_TAG_NONCE, value: nonce },
        { tag: huks.HuksTag.HUKS_TAG_ASSOCIATED_DATA, value: AudioVault.textBytes(AAD_TEXT) },
        { tag: huks.HuksTag.HUKS_TAG_AE_TAG, value: tag }
      ];
      const session = await huks.initSession(KEY_ALIAS, { properties });
      const result = await huks.finishSession(session.handle, { properties, inData: data });
      return result.outData ? new Uint8Array(result.outData) : null;
    } catch (e) {
      hilog.warn(0x0000, LOG_TAG, 'chunk decrypt failed: %{public}s', `${e}`);
      return null;
    }
  }

  private static textBytes(text: string): Uint8Array {
    const out: Uint8Array = new Uint8Array(text.length);
    for (let i = 0; i < text.length; i++) {
      out[i] = text.charCodeAt(i) & 0xFF;
    }
    return out;
  }

  private static writeFile(path: string, bytes: Uint8Array): void {
    const file = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
    try {
      fs.writeSync(file.fd, bytes.buffer as ArrayBuffer);
    } finally {
      fs.closeSync(file);
    }
  }

  private static readFile(path: string): Uint8Array {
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
      return new Uint8Array(buffer, 0, read > 0 ? read : 0);
    } finally {
      fs.closeSync(file);
    }
  }

  static readManifest(context: common.UIAbilityContext, meetingId: string): AudioManifest | null {
    const path: string = AudioVault.manifestPath(context, meetingId);
    if (!fs.accessSync(path)) return null;
    try {
      const raw: string = util.TextDecoder.create('utf-8').decodeToString(AudioVault.readFile(path));
      return JSON.parse(raw) as AudioManifest;
    } catch (_e) {
      return null;
    }
  }

  private static writeManifest(context: common.UIAbilityContext, manifest: AudioManifest): void {
    const dir: string = AudioVault.sessionDir(context, manifest.meetingId);
    if (!fs.accessSync(dir)) fs.mkdirSync(dir, true);
    AudioVault.writeFile(AudioVault.manifestPath(context, manifest.meetingId),
      AudioVault.textBytes(JSON.stringify(manifest)));
  }

  static async createSession(context: common.UIAbilityContext, meetingId: string, title: string): Promise<void> {
    const manifest: AudioManifest = {
      meetingId: meetingId,
      title: '',
      startedAt: Date.now(),
      durationMs: 0,
      chunkMs: AppConstants.CHUNK_MS,
      sampleRate: AppConstants.SAMPLE_RATE,
      channels: AppConstants.CHANNEL,
      bitDepth: AppConstants.BIT_DEPTH,
      encrypted: false,
      chunkCount: 0,
      status: 'recording'
    };
    AudioVault.writeManifest(context, manifest);
  }

  /** 写入一个分片；返回本片是否成功加密。 */
  static async appendChunk(context: common.UIAbilityContext, meetingId: string, index: number,
    pcm: Uint8Array): Promise<boolean> {
    const dir: string = AudioVault.sessionDir(context, meetingId);
    if (!fs.accessSync(dir)) fs.mkdirSync(dir, true);
    const encrypted: Uint8Array | null = await AudioVault.encryptBytes(pcm);
    if (encrypted) {
      AudioVault.writeFile(`${dir}/chunk_${AudioVault.pad4(index)}.msc`, encrypted);
    } else {
      AudioVault.writeFile(`${dir}/chunk_${AudioVault.pad4(index)}.pcm`, pcm);
    }
    const manifest: AudioManifest | null = AudioVault.readManifest(context, meetingId);
    if (manifest) {
      manifest.chunkCount = index + 1;
      manifest.encrypted = encrypted !== null;
      AudioVault.writeManifest(context, manifest);
    }
    return encrypted !== null;
  }

  static async finalize(context: common.UIAbilityContext, meetingId: string, status: MeetingStatus,
    durationMs: number): Promise<void> {
    const manifest: AudioManifest | null = AudioVault.readManifest(context, meetingId);
    if (!manifest) return;
    manifest.status = status;
    manifest.durationMs = durationMs;
    AudioVault.writeManifest(context, manifest);
  }

  static listPending(context: common.UIAbilityContext): RecordingSnapshot[] {
    const result: RecordingSnapshot[] = [];
    const root: string = AudioVault.root(context);
    if (!fs.accessSync(root)) return result;
    let names: string[] = [];
    try {
      names = fs.listFileSync(root);
    } catch (_e) {
      return result;
    }
    for (let i = 0; i < names.length; i++) {
      const manifest: AudioManifest | null = AudioVault.readManifest(context, names[i]);
      if (!manifest || manifest.status !== 'recording') continue;
      result.push({
        meetingId: manifest.meetingId,
        title: manifest.title,
        startedAt: manifest.startedAt,
        durationMs: manifest.durationMs,
        chunkCount: manifest.chunkCount,
        encrypted: manifest.encrypted
      });
    }
    return result;
  }

  static async ensureWav(context: common.UIAbilityContext, meetingId: string): Promise<string> {
    const cachePath: string = `${context.cacheDir}/meetscribe_${meetingId}.wav`;
    if (fs.accessSync(cachePath) && fs.statSync(cachePath).size > 44) return cachePath;
    const tempPath: string = `${cachePath}.tmp`;
    const pcmPath: string = `${tempPath}.pcm`;
    const dir: string = AudioVault.sessionDir(context, meetingId);
    if (!fs.accessSync(dir)) return '';
    let names: string[] = [];
    try {
      names = fs.listFileSync(dir);
    } catch (_e) {
      return '';
    }
    const chunks: string[] = [];
    for (let i = 0; i < names.length; i++) {
      if (names[i].startsWith('chunk_')) chunks.push(`${dir}/${names[i]}`);
    }
    chunks.sort();
    if (chunks.length === 0) return '';

    let dataBytes: number = 0;
    try {
      const pcmFile = fs.openSync(pcmPath, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
      try {
        for (let i = 0; i < chunks.length; i++) {
          const raw: Uint8Array = AudioVault.readFile(chunks[i]);
          if (raw.length === 0) continue;
          let pcm: Uint8Array | null = raw;
          if (raw.length > HEADER_BYTES && AudioVault.isEncryptedFrame(raw)) {
            pcm = await AudioVault.decryptBytes(raw);
          }
          if (!pcm || pcm.length === 0) continue;
          fs.writeSync(pcmFile.fd, pcm.buffer.slice(pcm.byteOffset, pcm.byteOffset + pcm.length) as ArrayBuffer);
          dataBytes += pcm.length;
        }
      } finally {
        fs.closeSync(pcmFile);
      }
    } catch (e) {
      hilog.warn(0x0000, LOG_TAG, 'decode chunks failed: %{public}s', `${e}`);
    }

    if (dataBytes > 0) {
      try {
        const out = fs.openSync(tempPath, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
        try {
          fs.writeSync(out.fd, AudioVault.wavHeader(dataBytes).buffer as ArrayBuffer);
          const src = fs.openSync(pcmPath, fs.OpenMode.READ_ONLY);
          try {
            const buffer: ArrayBuffer = new ArrayBuffer(64 * 1024);
            while (true) {
              const read: number = fs.readSync(src.fd, buffer);
              if (read <= 0) break;
              fs.writeSync(out.fd, buffer, { length: read });
            }
          } finally {
            fs.closeSync(src);
          }
        } finally {
          fs.closeSync(out);
        }
      } catch (e) {
        hilog.warn(0x0000, LOG_TAG, 'wav pack failed: %{public}s', `${e}`);
        return '';
      }
      try {
        fs.renameSync(tempPath, cachePath);
        if (fs.accessSync(pcmPath)) fs.unlinkSync(pcmPath);
      } catch (_e) {
        return '';
      }
      return cachePath;
    }
    try {
      if (fs.accessSync(pcmPath)) fs.unlinkSync(pcmPath);
      if (fs.accessSync(tempPath)) fs.unlinkSync(tempPath);
    } catch (_e) {
    }
    return '';
  }

  private static isEncryptedFrame(bytes: Uint8Array): boolean {
    return bytes.length > HEADER_BYTES
      && bytes[0] === 0x4D && bytes[1] === 0x53 && bytes[2] === 0x56 && bytes[3] === 0x31;
  }

  private static wavHeader(dataBytes: number): Uint8Array {
    const h: Uint8Array = new Uint8Array(44);
    AudioVault.putText(h, 0, 'RIFF');
    AudioVault.putU32(h, 4, 36 + dataBytes);
    AudioVault.putText(h, 8, 'WAVE');
    AudioVault.putText(h, 12, 'fmt ');
    AudioVault.putU32(h, 16, 16);
    AudioVault.putU16(h, 20, 1);
    AudioVault.putU16(h, 22, 1);
    AudioVault.putU32(h, 24, 16000);
    AudioVault.putU32(h, 28, 32000);
    AudioVault.putU16(h, 32, 2);
    AudioVault.putU16(h, 34, 16);
    AudioVault.putText(h, 36, 'data');
    AudioVault.putU32(h, 40, dataBytes);
    return h;
  }

  private static putText(target: Uint8Array, offset: number, text: string): void {
    for (let i = 0; i < text.length; i++) {
      target[offset + i] = text.charCodeAt(i) & 0xFF;
    }
  }

  private static putU32(target: Uint8Array, offset: number, value: number): void {
    target[offset] = value & 0xFF;
    target[offset + 1] = (value >> 8) & 0xFF;
    target[offset + 2] = (value >> 16) & 0xFF;
    target[offset + 3] = (value >> 24) & 0xFF;
  }

  private static putU16(target: Uint8Array, offset: number, value: number): void {
    target[offset] = value & 0xFF;
    target[offset + 1] = (value >> 8) & 0xFF;
  }

  private static pad4(value: number): string {
    let s: string = `${value}`;
    while (s.length < 4) s = `0${s}`;
    return s;
  }

  static deleteSession(context: common.UIAbilityContext, meetingId: string): void {
    const dir: string = AudioVault.sessionDir(context, meetingId);
    const cachePath: string = `${context.cacheDir}/meetscribe_${meetingId}.wav`;
    try {
      if (fs.accessSync(cachePath)) fs.unlinkSync(cachePath);
      if (!fs.accessSync(dir)) return;
      const names: string[] = fs.listFileSync(dir);
      for (let i = 0; i < names.length; i++) {
        fs.unlinkSync(`${dir}/${names[i]}`);
      }
      fs.rmdirSync(dir);
    } catch (e) {
      hilog.warn(0x0000, LOG_TAG, 'delete session failed: %{public}s', `${e}`);
    }
  }
}
