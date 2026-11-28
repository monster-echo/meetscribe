import { speechRecognizer } from '@kit.CoreSpeechKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppConstants } from '../common/Constants';

const LOG_TAG: string = 'MeetScribeAsr';

export interface AsrCallbacks {
  onStarted: () => void;
  onPartial: (text: string) => void;
  onFinal: (text: string) => void;
  onComplete: () => void;
  onError: (code: number, message: string) => void;
}

/**
 * Core Speech Kit 离线长语音封装。
 *
 * 约束（官方 API）：
 * - online = 1 即离线模式（当前仅支持离线）；
 * - writeAudio 每次只接受 640 或 1280 字节，间隔 20/40ms；
 * - 必须先 setListener + startListening，再 writeAudio；
 * - 录音文件模式与麦克风模式共用同一条 writeAudio 链路。
 */
export class OfflineAsrService {
  private engine: speechRecognizer.SpeechRecognitionEngine | null = null;
  private creating: boolean = false;
  private sessionId: string = '';
  private started: boolean = false;
  private finishing: boolean = false;
  private callbacks: AsrCallbacks | null = null;
  private queued: Uint8Array[] = [];
  private lastFinalText: string = '';
  private unavailableReason: string = '';

  isUnavailable(): boolean {
    return this.unavailableReason.length > 0;
  }

  unavailableText(): string {
    return this.unavailableReason;
  }

  async prepare(): Promise<boolean> {
    if (this.engine) return true;
    if (this.creating) return false;
    this.creating = true;
    try {
      const extraParams: Record<string, Object> = {
        'locate': 'CN',
        'recognizerMode': 'long'
      };
      const params: speechRecognizer.CreateEngineParams = {
        language: 'zh-CN',
        online: 1,
        extraParams: extraParams
      };
      this.engine = await speechRecognizer.createEngine(params);
      this.installListener();
      hilog.info(0x0000, LOG_TAG, 'offline engine ready');
      return true;
    } catch (e) {
      this.unavailableReason = '当前设备离线语音引擎不可用，录音已保存，稍后可重试转写';
      hilog.warn(0x0000, LOG_TAG, 'createEngine failed: %{public}s', `${e}`);
      return false;
    } finally {
      this.creating = false;
    }
  }

  private installListener(): void {
    if (!this.engine) return;
    const listener: speechRecognizer.RecognitionListener = {
      onStart: (sessionId: string, eventMessage: string) => {
        if (sessionId !== this.sessionId) return;
        this.started = true;
        this.flushQueue();
        if (this.callbacks) this.callbacks.onStarted();
      },
      onEvent: (sessionId: string, eventCode: number, eventMessage: string) => {
        // vadBegin / vadEnd 仅用于调试，不改变业务状态
      },
      onResult: (sessionId: string, result: speechRecognizer.SpeechRecognitionResult) => {
        if (sessionId !== this.sessionId || !this.callbacks) return;
        const text: string = result.result ? result.result.trim() : '';
        if (text.length === 0) return;
        if (!result.isFinal) {
          this.callbacks.onPartial(text);
          return;
        }
        if (text === this.lastFinalText) return;
        this.lastFinalText = text;
        this.callbacks.onFinal(text);
      },
      onComplete: (sessionId: string, eventMessage: string) => {
        if (sessionId !== this.sessionId) return;
        if (this.callbacks) this.callbacks.onComplete();
        this.started = false;
        this.finishing = false;
      },
      onError: (sessionId: string, errorCode: number, errorMessage: string) => {
        if (sessionId !== this.sessionId) return;
        this.started = false;
        this.finishing = false;
        if (errorCode === 1002200002) {
          this.unavailableReason = '语音引擎繁忙，请稍后重试';
        } else {
          this.unavailableReason = `语音引擎暂不可用（${errorCode}）`;
        }
        hilog.warn(0x0000, LOG_TAG, 'asr error %{public}d %{public}s', errorCode, errorMessage);
        if (this.callbacks) this.callbacks.onError(errorCode, errorMessage);
      }
    };
    this.engine.setListener(listener);
  }

  async start(callbacks: AsrCallbacks, hotWords: string[]): Promise<boolean> {
    this.callbacks = callbacks;
    this.queued = [];
    this.lastFinalText = '';
    this.finishing = false;
    this.started = false;
    if (!await this.prepare()) {
      callbacks.onError(-1, this.unavailableReason);
      return false;
    }
    if (!this.engine) {
      callbacks.onError(-1, '引擎未初始化');
      return false;
    }
    const sessionId: string = `ms_${Date.now()}`;
    this.sessionId = sessionId;
    try {
      const option: Record<string, Object> = { 'enablePartialResult': true };
      const extra: Record<string, Object> = {
        'recognitionMode': 1,
        'vadBegin': 2000,
        'vadEnd': 800,
        'maxAudioDuration': 8 * 60 * 60 * 1000,
        'recognizerOption': option,
        'sessionGeneralLexicon': hotWords.slice(0, 200)
      };
      const params: speechRecognizer.StartParams = {
        sessionId: sessionId,
        audioInfo: {
          audioType: 'pcm',
          sampleRate: AppConstants.SAMPLE_RATE,
          soundChannel: AppConstants.CHANNEL,
          sampleBit: AppConstants.BIT_DEPTH
        },
        extraParams: extra
      };
      this.engine.startListening(params);
      return true;
    } catch (e) {
      this.unavailableReason = '无法启动离线语音引擎，录音仍会继续并安全保存';
      hilog.warn(0x0000, LOG_TAG, 'startListening failed: %{public}s', `${e}`);
      callbacks.onError(-1, this.unavailableReason);
      return false;
    }
  }

  writeAudio(frame: Uint8Array): void {
    if (!this.engine || frame.length === 0) return;
    if (!this.started) {
      if (this.queued.length < 400) this.queued.push(frame);
      return;
    }
    try {
      this.engine.writeAudio(this.sessionId, frame);
    } catch (e) {
      this.started = false;
      this.unavailableReason = '语音写入中断，录音文件不受影响';
      hilog.warn(0x0000, LOG_TAG, 'writeAudio failed: %{public}s', `${e}`);
      if (this.callbacks) this.callbacks.onError(-1, this.unavailableReason);
    }
  }

  private flushQueue(): void {
    const pending: Uint8Array[] = this.queued;
    this.queued = [];
    for (let i = 0; i < pending.length; i++) {
      this.writeAudio(pending[i]);
    }
  }

  finish(): void {
    if (!this.engine || this.finishing) return;
    this.finishing = true;
    try {
      this.engine.finish(this.sessionId);
    } catch (e) {
      hilog.warn(0x0000, LOG_TAG, 'finish failed: %{public}s', `${e}`);
    }
  }

  cancel(): void {
    if (!this.engine) return;
    try {
      this.engine.cancel(this.sessionId);
    } catch (_e) {
    }
    this.started = false;
    this.finishing = false;
    this.queued = [];
  }

  shutdown(): void {
    if (!this.engine) return;
    try {
      this.engine.shutdown();
    } catch (_e) {
    }
    this.engine = null;
    this.started = false;
    this.finishing = false;
    this.callbacks = null;
    this.queued = [];
  }
}
