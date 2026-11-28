import { common, Configuration, ConfigurationConstant, EnvironmentCallback } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { ThemeMode } from './Types';

/**
 * 主题：把浅色/深色偏好落到 ApplicationContext.setColorMode，
 * resources/base 与 resources/dark 的 color.json 随之生效。
 * 窗口底色与系统栏在配置回调里同步，避免状态栏先白后黑。
 */
export class ThemeManager {
  private static appContext: common.ApplicationContext | null = null;
  private static mainWindow: window.Window | null = null;
  private static effectiveDark: boolean = false;

  static init(appContext: common.ApplicationContext, mainWindow: window.Window | null): void {
    ThemeManager.appContext = appContext;
    ThemeManager.mainWindow = mainWindow;
    try {
      const callback: EnvironmentCallback = {
        onConfigurationUpdated: (config: Configuration) => {
          if (config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK) {
            ThemeManager.effectiveDark = true;
            ThemeManager.applyChrome(true);
          } else if (config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT) {
            ThemeManager.effectiveDark = false;
            ThemeManager.applyChrome(false);
          }
        },
        onMemoryLevel: () => {
        }
      };
      appContext.on('environment', callback);
    } catch (_e) {
      hilog.warn(0x0000, 'MeetScribeTheme', 'environment callback unavailable');
    }
  }

  static applyMode(mode: ThemeMode): void {
    const colorMode: ConfigurationConstant.ColorMode = mode === 'light'
      ? ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT
      : mode === 'dark'
        ? ConfigurationConstant.ColorMode.COLOR_MODE_DARK
        : ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
    try {
      ThemeManager.appContext?.setColorMode(colorMode);
    } catch (_e) {
      // Non-fatal
    }
    if (mode === 'light') {
      ThemeManager.effectiveDark = false;
      ThemeManager.applyChrome(false);
    } else if (mode === 'dark') {
      ThemeManager.effectiveDark = true;
      ThemeManager.applyChrome(true);
    }
    AppStorage.setOrCreate('themeMode', mode);
  }

  static isDark(): boolean {
    return ThemeManager.effectiveDark;
  }

  static applyChrome(dark: boolean): void {
    const win: window.Window | null = ThemeManager.mainWindow;
    if (!win) return;
    const bg: string = dark ? '#000000' : '#F5F6F7';
    const fg: string = dark ? '#F2F3F5' : '#1F2329';
    try {
      win.setWindowBackgroundColor(bg);
      win.setWindowSystemBarProperties({
        statusBarColor: bg,
        statusBarContentColor: fg,
        navigationBarColor: bg,
        navigationBarContentColor: fg
      }).catch(() => {
      });
    } catch (_e) {
      // Non-fatal
    }
  }

  /** 涉密会议打开时禁止截屏/录屏/最近任务预览。 */
  static async setPrivacyMode(enable: boolean): Promise<void> {
    const win: window.Window | null = ThemeManager.mainWindow;
    if (!win) return;
    try {
      await win.setWindowPrivacyMode(enable);
    } catch (_e) {
      hilog.warn(0x0000, 'MeetScribeTheme', 'privacy mode unavailable');
    }
  }
}
