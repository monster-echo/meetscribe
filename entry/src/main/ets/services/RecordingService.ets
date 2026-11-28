import { common, wantAgent, WantAgent } from '@kit.AbilityKit';
import { audio } from '@kit.AudioKit';
import { backgroundTaskManager } from '@kit.BackgroundTasksKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppConstants } from '../common/Constants';
import { AudioVault } from './AudioVault';
import { AsrCallbacks, OfflineAsrService } from './OfflineAsrService';

const LOG_TAG: string = 'MeetScribeRecorder';

export interface RecordingCallbacks {
  onPartial: (text: string) => void;
  onFinal: (text: string, startMs: number, endMs: number, speakerIndex: number) => void;
  onElapsed: (elapsedMs: number) => void;
  onError: (message: string) => void;
  onAsrUnavailable: (message: string) => void;
}

export interface RecordingStopResult {
  durationMs: number;
  chunks: number;
  encrypted: boolean;
  asrOk: boolean;
}

/**
 * 轻量轮次说话人切分。
 *
 * 端侧声纹模型（ECAPA-TDNN）属于 V1.1；MVP 先根据「句间停顿 + 短时能量差」
 * 做 2 人轮次切分，保证转写不会糊成一段，并允许用户随时重命名/合并。
 * 这是有意的工程取舍，不伪装成声纹识别。
 */
class TurnDiarizer {
  private current: number = 0;
  private lastEndMs: number = 0;
  private lastEnergy: number = 0;

  assign(startMs: number, endMs: number, energy: number): number {
    if (this.lastEndMs > 0) {
      const gap: number = startMs - this.lastEndMs;
      const energyDelta: number = Math.abs(energy - this.lastEnergy);
      if (gap > 2600 || (gap > 900 && energyDelta > 0.045)) {
        this.current = (this.current + 1) % 2;
      }
    }
    this.lastEndMs = endMs;
    this.lastEnergy = energy;
    return this.current;
  }

  reset(): void {
    this.current = 0;
    this.lastEndMs = 0;
    this.lastEnergy = 0;
  }
}

/**
 * 录音主链路：AudioCapturer 16k/16bit/mono → ASR 实时转写 + 10 秒加密分片落盘。
 *
 * 录音期间只负责采集、切帧和落盘；所有 UI 状态通过 callbacks 回传，避免 service 反向依赖页面。
 */
export class RecordingService {
  private capturer: audio.AudioCapturer | null = null;
  private asr: OfflineAsrService = new OfflineAsrService();
  private context: common.UIAbilityContext | null = null;
  private meetingId: string = '';
  private callbacks: RecordingCallbacks | null = null;

  private state: string = 'idle';
  private startedAt: number = 0;
  private resumedAt: number = 0;
  private accumulatedMs: number = 0;
  private timerId: number = -1;
  private lastFlushAt: number = 0;
  private tickCount: number = 0;

  private chunkParts: Uint8Array[] = [];
  private chunkBytes: number = 0;
  private chunkIndex: number = 0;
  private encryptedAll: boolean = true;
  private writeChain: Promise<void> = Promise.resolve();

  private asrRemainder: Uint8Array = new Uint8Array(0);
  private lastFinalEndMs: number = 0;
  private lastFinalAt: number = 0;
  private energySum: number = 0;
  private energyCount: number = 0;
  private asrDone: boolean = false;
  private diarizer: TurnDiarizer = new TurnDiarizer();
  private background: boolean = false;

  private elapsedMs(): number {
    if (this.state === 'recording') {
      return this.accumulatedMs + (Date.now() - this.resumedAt);
    }
    return this.accumulatedMs;
  }

  getAsr(): OfflineAsrService {
    return this.asr;
  }

  isRecording(): boolean {
    return this.state === 'recording';
  }

  isPaused(): boolean {
    return this.state === 'paused';
  }

  async start(context: common.UIAbilityContext, meetingId: string, title: string, hotWords: string[],
    callbacks: RecordingCallbacks): Promise<boolean> {
    this.context = context;
    this.meetingId = meetingId;
    this.callbacks = callbacks;
    this.startedAt = Date.now();
    this.resumedAt = this.startedAt;
    this.accumulatedMs = 0;
    this.lastFlushAt = this.startedAt;
    this.tickCount = 0;
    this.chunkParts = [];
    this.chunkBytes = 0;
    this.chunkIndex = 0;
    this.encryptedAll = true;
    this.asrRemainder = new Uint8Array(0);
    this.lastFinalEndMs = 0;
    this.lastFinalAt = 0;
    this.energySum = 0;
    this.energyCount = 0;
    this.asrDone = false;
    this.diarizer.reset();
    this.state = 'recording';

    await AudioVault.createSession(context, meetingId, title);
    await this.startBackground();

    const asrCallbacks: AsrCallbacks = {
      onStarted: () => {
      },
      onPartial: (text: string) => {
        if (this.callbacks) this.callbacks.onPartial(text);
      },
      onFinal: (text: string) => {
        this.handleFinalText(text);
      },
      onComplete: () => {
        this.asrDone = true;
      },
      onError: (code: number, message: string) => {
        this.asrDone = true;
        if (this.callbacks) {
          this.callbacks.onAsrUnavailable(code === -1
            ? message
            : '离线语音引擎暂不可用，录音仍会完整保存在本机');
        }
      }
    };
    const asrOk: boolean = await this.asr.start(asrCallbacks, hotWords);
    if (!asrOk) {
      this.asrDone = true;
      hilog.warn(0x0000, LOG_TAG, 'asr start failed, audio-only mode');
    }

    const streamInfo: audio.AudioStreamInfo = {
      samplingRate: audio.AudioSamplingRate.SAMPLE_RATE_16000,
      channels: audio.AudioChannel.CHANNEL_1,
      sampleFormat: audio.AudioSampleFormat.SAMPLE_FORMAT_S16LE,
      encodingType: audio.AudioEncodingType.ENCODING_TYPE_RAW
    };
    const capturerInfo: audio.AudioCapturerInfo = {
      source: audio.SourceType.SOURCE_TYPE_MIC,
      capturerFlags: 0
    };
    const options: audio.AudioCapturerOptions = {
      streamInfo: streamInfo,
      capturerInfo: capturerInfo
    };
    try {
      this.capturer = await audio.createAudioCapturer(options);
      this.capturer.on('readData', (buffer: ArrayBuffer) => {
        this.onPcm(buffer);
      });
      await this.capturer.start();
    } catch (e) {
      this.state = 'idle';
      hilog.warn(0x0000, LOG_TAG, 'create capturer failed: %{public}s', `${e}`);
      if (this.callbacks) this.callbacks.onError('无法打开麦克风，请检查系统权限');
      this.asr.cancel();
      await this.stopBackground();
      return false;
    }

    this.timerId = setInterval(() => this.tick(), 500);
    return true;
  }

  private tick(): void {
    if (this.state !== 'recording') return;
    const elapsed: number = this.elapsedMs();
    if (this.callbacks) this.callbacks.onElapsed(elapsed);
    this.tickCount++;
    const now: number = Date.now();
    if (now - this.lastFlushAt >= AppConstants.CHUNK_MS || this.chunkBytes >= AppConstants.CHUNK_BYTES) {
      this.flushChunk();
      this.lastFlushAt = now;
    }
  }

  private onPcm(buffer: ArrayBuffer): void {
    if (this.state !== 'recording') return;
    const bytes: Uint8Array = new Uint8Array(buffer);
    this.collectChunk(bytes);
    this.feedAsr(bytes);
    this.collectEnergy(bytes);
  }

  private collectChunk(bytes: Uint8Array): void {
    this.chunkParts.push(new Uint8Array(bytes));
    this.chunkBytes += bytes.length;
    if (this.chunkBytes >= AppConstants.CHUNK_BYTES) {
      this.flushChunk();
      this.lastFlushAt = Date.now();
    }
  }

  private flushChunk(): void {
    if (this.chunkBytes === 0) return;
    let merged: Uint8Array = new Uint8Array(this.chunkBytes);
    let offset: number = 0;
    for (let i = 0; i < this.chunkParts.length; i++) {
      merged.set(this.chunkParts[i], offset);
      offset += this.chunkParts[i].length;
    }
    this.chunkParts = [];
    this.chunkBytes = 0;
    const index: number = this.chunkIndex;
    this.chunkIndex++;
    const ctx: common.UIAbilityContext | null = this.context;
    if (!ctx) return;
    this.writeChain = this.writeChain.then(async () => {
      const encrypted: boolean = await AudioVault.appendChunk(ctx, this.meetingId, index, merged);
      if (!encrypted) this.encryptedAll = false;
    }).catch((e: Object) => {
      hilog.warn(0x0000, LOG_TAG, 'chunk write failed: %{public}s', `${e}`);
    });
  }

  private feedAsr(bytes: Uint8Array): void {
    let joined: Uint8Array;
    if (this.asrRemainder.length === 0) {
      joined = bytes;
    } else {
      joined = new Uint8Array(this.asrRemainder.length + bytes.length);
      joined.set(this.asrRemainder, 0);
      joined.set(bytes, this.asrRemainder.length);
    }
    let offset: number = 0;
    while (joined.length - offset >= AppConstants.ASR_FRAME_BYTES) {
      const frame: Uint8Array = joined.slice(offset, offset + AppConstants.ASR_FRAME_BYTES);
      this.asr.writeAudio(frame);
      offset += AppConstants.ASR_FRAME_BYTES;
    }
    this.asrRemainder = offset < joined.length ? joined.slice(offset) : new Uint8Array(0);
  }

  private collectEnergy(bytes: Uint8Array): void {
    if (bytes.length < 2) return;
    let sum: number = 0;
    let count: number = 0;
    for (let i = 0; i + 1 < bytes.length; i += 32) {
      let sample: number = bytes[i] | (bytes[i + 1] << 8);
      if (sample > 32767) sample -= 65536;
      sum += Math.abs(sample);
      count++;
    }
    if (count > 0) {
      this.energySum += (sum / count) / 32768;
      this.energyCount++;
    }
  }

  private handleFinalText(text: string): void {
    const now: number = this.elapsedMs();
    const end: number = Math.max(now, this.lastFinalEndMs + 300);
    let start: number = this.lastFinalEndMs;
    if (start <= 0) {
      const estimate: number = Math.max(1000, Math.min(9000, text.length * 320));
      start = Math.max(0, end - estimate);
    }
    if (this.lastFinalAt > 0 && now - this.lastFinalAt > 3000) {
      start = Math.max(start, now - 3000);
    }
    const energy: number = this.energyCount > 0 ? this.energySum / this.energyCount : 0.02;
    this.energySum = 0;
    this.energyCount = 0;
    const speakerIndex: number = this.diarizer.assign(start, end, energy);
    this.lastFinalEndMs = end;
    this.lastFinalAt = now;
    if (this.callbacks) {
      this.callbacks.onFinal(text, start, end, speakerIndex);
    }
  }

  async pause(): Promise<void> {
    if (this.state !== 'recording') return;
    this.accumulatedMs = this.elapsedMs();
    this.state = 'paused';
    this.flushChunk();
    this.syncPartialAsrFrame();
    if (this.capturer) {
      try {
        await this.capturer.stop();
      } catch (_e) {
      }
    }
  }

  async resume(): Promise<void> {
    if (this.state !== 'paused') return;
    this.resumedAt = Date.now();
    this.lastFlushAt = this.resumedAt;
    this.state = 'recording';
    if (this.capturer) {
      try {
        await this.capturer.start();
      } catch (e) {
        if (this.callbacks) this.callbacks.onError('无法恢复录音，请重新开始');
      }
    }
  }

  private syncPartialAsrFrame(): void {
    if (this.asrRemainder.length > 0) {
      const padded: Uint8Array = new Uint8Array(AppConstants.ASR_FRAME_BYTES);
      padded.set(this.asrRemainder, 0);
      this.asr.writeAudio(padded);
      this.asrRemainder = new Uint8Array(0);
    }
  }

  async stop(): Promise<RecordingStopResult> {
    const durationMs: number = this.elapsedMs();
    this.accumulatedMs = durationMs;
    this.state = 'processing';
    if (this.timerId >= 0) {
      clearInterval(this.timerId);
      this.timerId = -1;
    }
    this.flushChunk();
    this.syncPartialAsrFrame();
    this.asr.finish();
    if (this.capturer) {
      try {
        this.capturer.off('readData');
        await this.capturer.stop();
        await this.capturer.release();
      } catch (_e) {
      }
      this.capturer = null;
    }
    await this.writeChain;
    for (let i = 0; i < 18 && !this.asrDone; i++) {
      await new Promise<void>((resolve: () => void) => {
        setTimeout(() => resolve(), 100);
      });
    }
    await AudioVault.finalize(this.context as common.UIAbilityContext, this.meetingId, 'interrupted', durationMs);
    await this.stopBackground();
    this.state = 'idle';
    if (this.callbacks && this.asr.isUnavailable()) {
      this.callbacks.onAsrUnavailable(this.asr.unavailableText());
    }
    return {
      durationMs: durationMs,
      chunks: this.chunkIndex,
      encrypted: this.encryptedAll,
      asrOk: !this.asr.isUnavailable()
    };
  }

  async cancel(): Promise<void> {
    this.state = 'idle';
    if (this.timerId >= 0) {
      clearInterval(this.timerId);
      this.timerId = -1;
    }
    this.asr.cancel();
    if (this.capturer) {
      try {
        this.capturer.off('readData');
        await this.capturer.stop();
        await this.capturer.release();
      } catch (_e) {
      }
      this.capturer = null;
    }
    this.chunkParts = [];
    this.chunkBytes = 0;
    await this.stopBackground();
  }

  private async startBackground(): Promise<void> {
    if (!this.context || this.background) return;
    try {
      const info: wantAgent.WantAgentInfo = {
        wants: [{ bundleName: AppConstants.BUNDLE_NAME, abilityName: 'EntryAbility' }],
        operationType: wantAgent.OperationType.START_ABILITY,
        requestCode: 0,
        wantAgentFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
      };
      const agent: WantAgent = await wantAgent.getWantAgent(info);
      await backgroundTaskManager.startBackgroundRunning(
        this.context,
        backgroundTaskManager.BackgroundMode.AUDIO_RECORDING,
        agent
      );
      this.background = true;
    } catch (e) {
      hilog.warn(0x0000, LOG_TAG, 'background task start failed: %{public}s', `${e}`);
    }
  }

  private async stopBackground(): Promise<void> {
    if (!this.context || !this.background) return;
    try {
      await backgroundTaskManager.stopBackgroundRunning(this.context);
    } catch (_e) {
    }
    this.background = false;
  }
}
