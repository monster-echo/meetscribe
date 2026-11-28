import { AbilityConstant, common, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { display, window } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppConstants } from '../common/Constants';
import { ThemeManager } from '../common/ThemeManager';
import { AppSettings, LaunchAction, ThemeMode } from '../common/Types';
import { AppStore } from '../services/AppStore';

const LOG_TAG: string = 'MeetScribeAbility';

/**
 * 应用入口。负责首帧主题（避免先白后黑）、窗口断点，以及把桌面卡片 / 快捷方式的
 * menuCode 暂存成 LaunchAction，等 Store 初始化且隐私同意后再执行。
 */
export default class EntryAbility extends UIAbility {
  private mainWindow: window.Window | null = null;

  private readSavedTheme(): ThemeMode {
    try {
      const prefs = preferences.getPreferencesSync(this.context, { name: AppConstants.PREFS_NAME });
      const raw: string = prefs.getSync(AppConstants.SETTINGS_KEY, '') as string;
      if (!raw) return 'system';
      const parsed: AppSettings = JSON.parse(raw) as AppSettings;
      if (parsed.themeMode === 'light' || parsed.themeMode === 'dark') return parsed.themeMode;
      return 'system';
    } catch (_e) {
      return 'system';
    }
  }

  private updateLayout(win: window.Window): void {
    try {
      const rect = win.getWindowProperties().windowRect;
      const d = display.getDefaultDisplaySync();
      const density: number = d.densityPixels > 0 ? d.densityPixels : 2;
      AppStore.getInstance().updateWindow(rect.width / density);
    } catch (_e) {
      AppStore.getInstance().updateWindow(360);
    }
  }

  private parameter(want: Want, key: string): string {
    if (!want.parameters) return '';
    const value: Object | undefined = want.parameters[key];
    if (typeof value === 'string') return value;
    if (typeof value === 'number') return `${value}`;
    return '';
  }

  private intake(want: Want): void {
    const menu: string = this.parameter(want, 'menuCode').length > 0
      ? this.parameter(want, 'menuCode') : this.parameter(want, 'action');
    if (menu.length === 0) return;
    let action: string = '';
    if (menu === 'start_record' || menu === 'record') action = 'start_record';
    else if (menu === 'generate_minutes' || menu === 'minutes') action = 'generate_minutes';
    else if (menu === 'search' || menu === 'budget') action = 'search';
    else if (menu === 'open_meeting') action = 'open_meeting';
    if (action.length === 0) return;
    const launch: LaunchAction = {
      action: action,
      meetingId: this.parameter(want, 'meetingId'),
      query: this.parameter(want, 'query'),
      autoStart: true
    };
    AppStore.getInstance().receiveLaunch(launch);
  }

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    this.intake(want);
  }

  onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    this.intake(want);
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    const savedTheme: ThemeMode = this.readSavedTheme();
    const appContext: common.ApplicationContext = this.context.getApplicationContext();
    if (savedTheme === 'light' || savedTheme === 'dark') {
      try {
        appContext.setColorMode(savedTheme === 'dark'
          ? ConfigurationConstant.ColorMode.COLOR_MODE_DARK
          : ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT);
      } catch (_e) {
      }
    }

    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(0x0000, LOG_TAG, 'load content failed: %{public}s', err.message);
        return;
      }
      try {
        const win: window.Window = windowStage.getMainWindowSync();
        this.mainWindow = win;
        ThemeManager.init(appContext, win);
        ThemeManager.applyMode(savedTheme);
        this.updateLayout(win);
        win.on('windowSizeChange', (size: window.Size) => {
          this.updateLayout(win);
        });
      } catch (e) {
        hilog.warn(0x0000, LOG_TAG, 'window setup failed: %{public}s', `${e}`);
      }
    });
  }

  onWindowStageDestroy(): void {
    this.mainWindow = null;
  }

  onForeground(): void {
  }

  onBackground(): void {
  }
}
