import { abilityAccessCtrl, common, Permissions } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { calendarManager } from '@kit.CalendarKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { ActionItem, CalendarResult } from '../common/Types';

const LOG_TAG: string = 'MeetScribeCalendar';

/** 把会议抽取的督办事项写入系统日历；权限在用户点击「加入日历」时才申请。 */
export class CalendarService {
  static async addTodo(context: common.UIAbilityContext, todo: ActionItem, meetingTitle: string): Promise<CalendarResult> {
    try {
      const permissions: Permissions[] = ['ohos.permission.READ_CALENDAR', 'ohos.permission.WRITE_CALENDAR'];
      const atManager = abilityAccessCtrl.createAtManager();
      const result = await atManager.requestPermissionsFromUser(context, permissions);
      let granted: boolean = true;
      for (let i = 0; i < result.authResults.length; i++) {
        if (result.authResults[i] !== 0) granted = false;
      }
      if (!granted) {
        return { success: false, message: '未获得日历权限，已保留应用内待办' };
      }
      const manager = calendarManager.getCalendarManager(context);
      const calendar = await manager.getCalendar();
      const start: number = CalendarService.resolveStart(todo.dueDateText);
      const event: calendarManager.Event = {
        title: `督办：${todo.content.length > 48 ? todo.content.substring(0, 48) : todo.content}`,
        description: `${meetingTitle}\n${todo.assignee ? `负责人：${todo.assignee}\n` : ''}来自密记端侧会议纪要`,
        type: calendarManager.EventType.NORMAL,
        startTime: start,
        endTime: start + 30 * 60 * 1000,
        reminderTime: [10]
      };
      const eventId: number = await calendar.addEvent(event);
      return { success: true, message: `已加入系统日历（日程 ${eventId}）` };
    } catch (e) {
      hilog.warn(0x0000, LOG_TAG, 'add event failed: %{public}s', `${e}`);
      const biz: BusinessError = e as BusinessError;
      return { success: false, message: biz.code ? `写入日历失败（${biz.code}）` : '当前设备不支持写入日历' };
    }
  }

  private static resolveStart(dueText: string): number {
    const now: Date = new Date();
    const start: Date = new Date(now.getFullYear(), now.getMonth(), now.getDate() + 1, 9, 0, 0, 0);
    if (dueText.indexOf('明天') >= 0) return start.getTime();
    if (dueText.indexOf('今天') >= 0) return new Date().getTime() + 60 * 60 * 1000;
    const weekdays: string[] = ['日', '一', '二', '三', '四', '五', '六'];
    for (let i = 0; i < weekdays.length; i++) {
      if (dueText.indexOf(`周${weekdays[i]}`) >= 0 || dueText.indexOf(`星期${weekdays[i]}`) >= 0) {
        const target: number = i;
        const current: number = now.getDay();
        let delta: number = target - current;
        if (delta <= 0) delta += 7;
        const d: Date = new Date(now.getFullYear(), now.getMonth(), now.getDate() + delta, 9, 0, 0, 0);
        return d.getTime();
      }
    }
    const monthDay: RegExp = new RegExp('(\\d{1,2})月(\\d{1,2})日');
    const match: RegExpExecArray | null = monthDay.exec(dueText);
    if (match) {
      const month: number = Number(match[1]) - 1;
      const day: number = Number(match[2]);
      const d: Date = new Date(now.getFullYear(), month, day, 9, 0, 0, 0);
      if (d.getTime() < Date.now()) d.setFullYear(now.getFullYear() + 1);
      return d.getTime();
    }
    return start.getTime();
  }
}
