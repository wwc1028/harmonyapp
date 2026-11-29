import { calendarManager } from '@kit.CalendarKit';
import { abilityAccessCtrl, common, Permissions, PermissionRequestResult } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const LOG_DOMAIN: number = 0xD100;
const LOG_TAG: string = 'TodoCalendar';
const CALENDAR_ACCOUNT_NAME: string = 'com.naigai.daiban.reminder';
const CALENDAR_DISPLAY_NAME: string = '待办提醒';
const CALENDAR_COLOR: string = '#007DFF';
const EVENT_DURATION_MS: number = 30 * 60 * 1000;

export class CalendarReminderHelper {
  private static calendarObj: calendarManager.Calendar | null = null;

  static async requestPermissions(context: common.UIAbilityContext): Promise<boolean> {
    try {
      const atManager = abilityAccessCtrl.createAtManager();
      const permissions: Permissions[] = ['ohos.permission.READ_CALENDAR', 'ohos.permission.WRITE_CALENDAR'];
      const result: PermissionRequestResult =
        await atManager.requestPermissionsFromUser(context, permissions);
      for (let index = 0; index < result.authResults.length; index++) {
        if (result.authResults[index] !== 0) {
          return false;
        }
      }
      return true;
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(LOG_DOMAIN, LOG_TAG, 'request calendar permissions failed: %{public}s', err.message ?? '');
      return false;
    }
  }

  static async getCalendar(context: common.UIAbilityContext): Promise<calendarManager.Calendar | null> {
    if (CalendarReminderHelper.calendarObj !== null) {
      return CalendarReminderHelper.calendarObj;
    }
    const manager: calendarManager.CalendarManager = calendarManager.getCalendarManager(context);
    const account: calendarManager.CalendarAccount = {
      name: CALENDAR_ACCOUNT_NAME,
      type: calendarManager.CalendarType.LOCAL,
      displayName: CALENDAR_DISPLAY_NAME
    };
    try {
      CalendarReminderHelper.calendarObj = await manager.getCalendar(account);
    } catch (error) {
      const err = error as BusinessError;
      hilog.info(LOG_DOMAIN, LOG_TAG, 'get calendar by account failed: %{public}s, try to create', err.message ?? '');
      try {
        const created: calendarManager.Calendar = await manager.createCalendar(account);
        const config: calendarManager.CalendarConfig = {
          enableReminder: true,
          color: CALENDAR_COLOR
        };
        await created.setConfig(config);
        CalendarReminderHelper.calendarObj = created;
      } catch (createError) {
        const createErr = createError as BusinessError;
        hilog.error(LOG_DOMAIN, LOG_TAG, 'create calendar failed: %{public}s', createErr.message ?? '');
        return null;
      }
    }
    return CalendarReminderHelper.calendarObj;
  }

  static async addReminder(context: common.UIAbilityContext, title: string, reminderTime: number): Promise<number> {
    const calendar = await CalendarReminderHelper.getCalendar(context);
    if (calendar === null) {
      return 0;
    }
    try {
      const event: calendarManager.Event = {
        type: calendarManager.EventType.NORMAL,
        title: title,
        description: '来自待办事项应用',
        startTime: reminderTime,
        endTime: reminderTime + EVENT_DURATION_MS,
        reminderTime: [0]
      };
      const eventId: number = await calendar.addEvent(event);
      hilog.info(LOG_DOMAIN, LOG_TAG, 'add calendar reminder success, id: %{public}d', eventId);
      return eventId;
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(LOG_DOMAIN, LOG_TAG, 'add calendar reminder failed: %{public}s', err.message ?? '');
      return 0;
    }
  }

  static async removeReminder(context: common.UIAbilityContext, eventId: number): Promise<boolean> {
    const calendar = await CalendarReminderHelper.getCalendar(context);
    if (calendar === null) {
      return false;
    }
    try {
      await calendar.deleteEvent(eventId);
      hilog.info(LOG_DOMAIN, LOG_TAG, 'delete calendar reminder success, id: %{public}d', eventId);
      return true;
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(LOG_DOMAIN, LOG_TAG, 'delete calendar reminder failed: %{public}s', err.message ?? '');
      return false;
    }
  }
}
