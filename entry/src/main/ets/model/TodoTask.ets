import { hilog } from '@kit.PerformanceAnalysisKit';
import { BusinessError } from '@kit.BasicServicesKit';

const LOG_DOMAIN: number = 0xD100;
const LOG_TAG: string = 'TodoTask';

export enum TodoFilter {
  ALL = 0,
  ACTIVE = 1,
  DONE = 2
}

export class TodoTask {
  id: number;
  title: string;
  isDone: boolean;
  createTime: number;

  constructor(id: number, title: string, isDone: boolean, createTime: number) {
    this.id = id;
    this.title = title;
    this.isDone = isDone;
    this.createTime = createTime;
  }
}

interface TodoTaskRawItem {
  id: number;
  title: string;
  isDone: boolean;
  createTime: number;
}

export function parseTodoTasks(rawText: string): TodoTask[] {
  const result: TodoTask[] = [];
  if (rawText.length === 0) {
    return result;
  }
  try {
    const parsedItems = JSON.parse(rawText) as TodoTaskRawItem[];
    if (Array.isArray(parsedItems)) {
      for (let index = 0; index < parsedItems.length; index++) {
        const rawItem: TodoTaskRawItem = parsedItems[index];
        if (typeof rawItem.id === 'number' && typeof rawItem.title === 'string'
          && typeof rawItem.isDone === 'boolean' && rawItem.title.length > 0) {
          const createTime: number = typeof rawItem.createTime === 'number' ? rawItem.createTime : 0;
          result.push(new TodoTask(rawItem.id, rawItem.title, rawItem.isDone, createTime));
        }
      }
    }
  } catch (error) {
    const err = error as BusinessError;
    hilog.error(LOG_DOMAIN, LOG_TAG, 'parse todo tasks failed: %{public}s', err.message ?? '');
  }
  return result;
}

export function nextTodoId(taskList: TodoTask[]): number {
  let maxId = 0;
  for (let index = 0; index < taskList.length; index++) {
    if (taskList[index].id > maxId) {
      maxId = taskList[index].id;
    }
  }
  return maxId + 1;
}
