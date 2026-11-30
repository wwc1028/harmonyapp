import { preferences } from '@kit.ArkData';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { common } from '@kit.AbilityKit';
import { TodoTask, parseTodoTasks } from '../model/TodoTask';
import { AppContextHolder } from './AppContextHolder';
import { CalendarReminderHelper } from './CalendarReminderHelper';

const LOG_DOMAIN: number = 0xD100;
const LOG_TAG: string = 'TodoStore';
const PREFERENCES_NAME: string = 'daiban_store';
const KEY_TODO_TASKS: string = 'todo_tasks';

export class TodoStore {
  private static prefInstance: preferences.Preferences | null = null;

  private static async getPreferences(context: common.UIAbilityContext): Promise<preferences.Preferences> {
    if (TodoStore.prefInstance === null) {
      TodoStore.prefInstance = await preferences.getPreferences(context, PREFERENCES_NAME);
    }
    return TodoStore.prefInstance;
  }

  static async loadTasks(): Promise<TodoTask[]> {
    const context = AppContextHolder.getContext();
    if (context === null) {
      return [];
    }
    try {
      const prefInstance: preferences.Preferences = await TodoStore.getPreferences(context);
      const storedValue = await prefInstance.get(KEY_TODO_TASKS, '');
      if (typeof storedValue === 'string') {
        return parseTodoTasks(storedValue);
      }
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(LOG_DOMAIN, LOG_TAG, 'load tasks failed: %{public}s', err.message ?? '');
    }
    return [];
  }

  static persistTasks(taskList: TodoTask[]): void {
    const context = AppContextHolder.getContext();
    if (context === null) {
      return;
    }
    TodoStore.getPreferences(context).then((prefInstance: preferences.Preferences): Promise<void> => {
      return prefInstance.put(KEY_TODO_TASKS, JSON.stringify(taskList)).then((): Promise<void> => {
        return prefInstance.flush();
      });
    }).catch((error: BusinessError) => {
      hilog.error(LOG_DOMAIN, LOG_TAG, 'persist tasks failed: %{public}s', error.message ?? '');
    });
  }

  static async scheduleReminder(task: TodoTask): Promise<number> {
    if (task.reminderTime <= Date.now()) {
      hilog.info(LOG_DOMAIN, LOG_TAG, 'skip scheduling: reminder time already passed, task id: %{public}d', task.id);
      return -2;
    }
    const context = AppContextHolder.getContext();
    if (context === null) {
      return 0;
    }
    const granted: boolean = await CalendarReminderHelper.requestPermissions(context);
    if (!granted) {
      hilog.info(LOG_DOMAIN, LOG_TAG, 'calendar permission denied, task id: %{public}d', task.id);
      return -1;
    }
    return await CalendarReminderHelper.addReminder(context, task.title, task.reminderTime);
  }

  static cancelReminder(task: TodoTask): void {
    if (task.reminderId <= 0) {
      return;
    }
    const context = AppContextHolder.getContext();
    if (context === null) {
      return;
    }
    CalendarReminderHelper.removeReminder(context, task.reminderId);
  }
}
