import { BusinessError } from '@kit.BasicServicesKit';
import { media } from '@kit.MediaKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const LOG_TAG: string = 'MeetScribePlayer';

export interface PlaybackCallbacks {
  onTime: (positionMs: number) => void;
  onState: (playing: boolean) => void;
  onDuration: (durationMs: number) => void;
  onError: (message: string) => void;
}

/**
 * 会议回听：把解密拼装后的 WAV 交给系统 AVPlayer。
 *
 * 严格按状态机走：赋 fdSrc → 等 initialized → prepare → 等 prepared → play。
 * 直接赋值后立即 prepare 会报 "current state is idle"，这是 HarmonyOS AVPlayer 的老坑。
 */
export class PlaybackService {
  private player: media.AVPlayer | null = null;
  private fd: number = -1;
  private callbacks: PlaybackCallbacks | null = null;
  private loadedPath: string = '';
  private prepared: boolean = false;
  private playing: boolean = false;
  private durationMs: number = 0;

  setCallbacks(callbacks: PlaybackCallbacks): void {
    this.callbacks = callbacks;
  }

  isPlaying(): boolean {
    return this.playing;
  }

  getDuration(): number {
    return this.durationMs;
  }

  async load(path: string): Promise<boolean> {
    if (path.length === 0) return false;
    if (this.loadedPath === path && this.prepared) return true;
    await this.release();
    this.loadedPath = path;
    this.prepared = false;
    try {
      const file = fs.openSync(path, fs.OpenMode.READ_ONLY);
      this.fd = file.fd;
      const size: number = fs.statSync(file.fd).size;
      this.player = await media.createAVPlayer();
      const player: media.AVPlayer = this.player;
      await new Promise<boolean>((resolve: (value: boolean) => void) => {
        let settled: boolean = false;
        const done = (value: boolean) => {
          if (settled) return;
          settled = true;
          resolve(value);
        };
        player.on('stateChange', (state: media.AVPlayerState) => {
          if (state === 'initialized') {
            player.prepare().catch((e: BusinessError) => {
              hilog.warn(0x0000, LOG_TAG, 'prepare failed: %{public}s', e.message);
              done(false);
            });
          } else if (state === 'prepared') {
            this.prepared = true;
            if (this.callbacks) this.callbacks.onDuration(this.durationMs);
            done(true);
          } else if (state === 'playing') {
            this.playing = true;
            if (this.callbacks) this.callbacks.onState(true);
          } else if (state === 'paused' || state === 'completed' || state === 'stopped') {
            this.playing = false;
            if (this.callbacks) this.callbacks.onState(false);
          } else if (state === 'error') {
            done(false);
          }
        });
        player.on('timeUpdate', (time: number) => {
          if (this.callbacks) this.callbacks.onTime(time);
        });
        player.on('durationUpdate', (duration: number) => {
          this.durationMs = duration;
          if (this.callbacks) this.callbacks.onDuration(duration);
        });
        player.on('error', (err: BusinessError) => {
          hilog.warn(0x0000, LOG_TAG, 'avplayer error: %{public}s', err.message);
          if (this.callbacks) this.callbacks.onError('音频回放暂不可用');
          done(false);
        });
        player.fdSrc = { fd: this.fd, offset: 0, length: size };
        setTimeout(() => { done(false); }, 5000);
      });
      return this.prepared;
    } catch (e) {
      hilog.warn(0x0000, LOG_TAG, 'load failed: %{public}s', `${e}`);
      return false;
    }
  }

  async play(): Promise<void> {
    if (!this.player || !this.prepared) return;
    try {
      await this.player.play();
    } catch (_e) {
      if (this.callbacks) this.callbacks.onError('无法开始回放');
    }
  }

  async pause(): Promise<void> {
    if (!this.player || !this.prepared) return;
    try {
      await this.player.pause();
    } catch (_e) {
    }
  }

  async toggle(): Promise<void> {
    if (this.playing) await this.pause();
    else await this.play();
  }

  async seek(positionMs: number): Promise<void> {
    if (!this.player || !this.prepared) return;
    try {
      await this.player.seek(Math.max(0, positionMs), media.SeekMode.SEEK_PREV_SYNC);
    } catch (_e) {
    }
  }

  async setSpeed(rate: number): Promise<void> {
    if (!this.player || !this.prepared) return;
    try {
      await this.player.setSpeed(rate);
    } catch (_e) {
    }
  }

  async release(): Promise<void> {
    this.prepared = false;
    this.playing = false;
    this.loadedPath = '';
    if (this.player) {
      try {
        await this.player.release();
      } catch (_e) {
      }
      this.player = null;
    }
    if (this.fd >= 0) {
      try {
        fs.closeSync(this.fd);
      } catch (_e) {
      }
      this.fd = -1;
    }
  }
}
