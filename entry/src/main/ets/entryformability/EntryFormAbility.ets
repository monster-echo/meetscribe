import { Want } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { formBindingData, FormExtensionAbility, formInfo, formProvider } from '@kit.FormKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppConstants } from '../common/Constants';
import { CardSnapshot } from '../common/Types';

const LOG_TAG: string = 'MeetScribeForm';

/** 2x2 桌面卡片的数据提供者：只读 preferences 快照，绝不碰数据库或网络。 */
export default class EntryFormAbility extends FormExtensionAbility {
  private readSnapshot(): CardSnapshot {
    try {
      const prefs = preferences.getPreferencesSync(this.context, { name: AppConstants.PREFS_NAME });
      const raw: string = prefs.getSync(AppConstants.CARD_SNAPSHOT_KEY, '') as string;
      if (!raw) return this.empty();
      return JSON.parse(raw) as CardSnapshot;
    } catch (_e) {
      return this.empty();
    }
  }

  private empty(): CardSnapshot {
    return {
      hasRecent: false,
      recentTitle: '还没有会议记录',
      recentMeta: '点按开始第一场会议',
      isRecording: false,
      elapsedText: '00:00:00',
      latestLine: '',
      todoText: '暂无督办事项'
    };
  }

  private binding(snapshot: CardSnapshot): formBindingData.FormBindingData {
    return formBindingData.createFormBindingData({
      'hasRecent': snapshot.hasRecent,
      'recentTitle': snapshot.recentTitle,
      'recentMeta': snapshot.recentMeta,
      'isRecording': snapshot.isRecording,
      'elapsedText': snapshot.elapsedText,
      'latestLine': snapshot.latestLine,
      'todoText': snapshot.todoText
    });
  }

  onAddForm(want: Want): formBindingData.FormBindingData {
    return this.binding(this.readSnapshot());
  }

  onUpdateForm(formId: string): void {
    formProvider.updateForm(formId, this.binding(this.readSnapshot())).catch((e: Error) => {
      hilog.warn(0x0000, LOG_TAG, 'updateForm failed: %{public}s', e.message);
    });
  }

  onFormEvent(formId: string, message: string): void {
    if (message === 'refresh') this.onUpdateForm(formId);
  }

  onRemoveForm(formId: string): void {
    hilog.info(0x0000, LOG_TAG, 'form removed');
  }

  onAcquireFormState(want: Want): formInfo.FormState {
    return formInfo.FormState.READY;
  }
}
