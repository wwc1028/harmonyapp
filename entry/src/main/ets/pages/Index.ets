import { preferences } from '@kit.ArkData';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { TodoTask, TodoFilter, parseTodoTasks, nextTodoId, formatReminderTime } from '../model/TodoTask';
import { AppContextHolder } from '../common/AppContextHolder';
import { CalendarReminderHelper } from '../common/CalendarReminderHelper';

const LOG_DOMAIN: number = 0xD100;
const LOG_TAG: string = 'TodoIndex';
const PREFERENCES_NAME: string = 'daiban_store';
const KEY_TODO_TASKS: string = 'todo_tasks';
const BRAND_COLOR: string = '#007DFF';
const DELETE_COLOR: string = '#E84026';

@Component
struct TodoFilterChip {
  @Prop chipLabel: string = '';
  @Prop chipCount: number = 0;
  @Prop chipSelected: boolean = false;
  @Prop chipFilter: TodoFilter = TodoFilter.ALL;
  onChipClicked: (filter: TodoFilter) => void = (filter: TodoFilter) => {};

  build() {
    if (this.chipSelected) {
      Text(`${this.chipLabel} ${this.chipCount}`)
        .fontSize(14)
        .fontColor(Color.White)
        .fontWeight(FontWeight.Medium)
        .padding({ left: 14, right: 14, top: 7, bottom: 7 })
        .borderRadius(16)
        .backgroundColor(BRAND_COLOR)
        .onClick(() => {
          this.onChipClicked(this.chipFilter);
        })
    } else {
      Text(`${this.chipLabel} ${this.chipCount}`)
        .fontSize(14)
        .fontColor($r('sys.color.ohos_id_color_text_secondary'))
        .padding({ left: 14, right: 14, top: 7, bottom: 7 })
        .borderRadius(16)
        .backgroundColor($r('sys.color.ohos_id_color_sub_background'))
        .onClick(() => {
          this.onChipClicked(this.chipFilter);
        })
    }
  }
}

@CustomDialog
struct NoteEditDialog {
  controller?: CustomDialogController;
  @Link noteText: string;
  onConfirmed: () => void = () => {};
  onCanceled: () => void = () => {};

  build() {
    Column({ space: 16 }) {
      Text('备注')
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('sys.color.ohos_id_color_text_primary'))
      TextArea({ text: this.noteText, placeholder: '输入备注内容（可选）' })
        .height(110)
        .maxLength(200)
        .fontSize(15)
        .fontColor($r('sys.color.ohos_id_color_text_primary'))
        .placeholderColor($r('sys.color.ohos_id_color_text_hint'))
        .backgroundColor($r('sys.color.ohos_id_color_sub_background'))
        .borderRadius(10)
        .onChange((value: string) => {
          this.noteText = value;
        })
      Row({ space: 10 }) {
        Button('取消')
          .layoutWeight(1)
          .height(38)
          .fontSize(14)
          .fontColor($r('sys.color.ohos_id_color_text_secondary'))
          .backgroundColor($r('sys.color.ohos_id_color_sub_background'))
          .onClick(() => {
            this.onCanceled();
            this.controller?.close();
          })
        Button('清除')
          .layoutWeight(1)
          .height(38)
          .fontSize(14)
          .fontColor(DELETE_COLOR)
          .backgroundColor($r('sys.color.ohos_id_color_sub_background'))
          .onClick(() => {
            this.noteText = '';
          })
        Button('确定')
          .layoutWeight(1)
          .height(38)
          .fontSize(14)
          .fontColor(Color.White)
          .backgroundColor(BRAND_COLOR)
          .onClick(() => {
            this.onConfirmed();
            this.controller?.close();
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding(20)
  }
}

@Entry
@Component
struct Index {
  @State taskList: TodoTask[] = [];
  @State visibleTasks: TodoTask[] = [];
  @State inputText: string = '';
  @State filterType: TodoFilter = TodoFilter.ALL;
  @State pendingCount: number = 0;
  @State doneCount: number = 0;
  @State newTaskReminderTime: number = 0;
  @State newTaskNote: string = '';
  @State noteDialogText: string = '';
  private noteEditingTaskId: number = -1;
  private noteDialogBackup: string = '';
  private dataPreferences: preferences.Preferences | null = null;
  noteDialogController: CustomDialogController = new CustomDialogController({
    builder: NoteEditDialog({
      noteText: this.noteDialogText,
      onConfirmed: (): void => {
        this.onNoteDialogConfirm();
      },
      onCanceled: (): void => {
        this.onNoteDialogCancel();
      }
    }),
    autoCancel: false,
    alignment: DialogAlignment.Center
  });

  aboutToAppear(): void {
    this.loadTasks().then((): void => {
      this.repairCalendarReminders();
    });
  }

  private async loadTasks(): Promise<void> {
    try {
      const appContext = this.getUIContext().getHostContext();
      if (appContext === undefined) {
        return;
      }
      const prefInstance: preferences.Preferences =
        await preferences.getPreferences(appContext, PREFERENCES_NAME);
      this.dataPreferences = prefInstance;
      const storedValue = await prefInstance.get(KEY_TODO_TASKS, '');
      if (typeof storedValue === 'string') {
        this.taskList = parseTodoTasks(storedValue);
        this.refreshView();
      }
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(LOG_DOMAIN, LOG_TAG, 'load tasks failed: %{public}s', err.message ?? '');
    }
  }

  private persistTasks(): void {
    const prefInstance = this.dataPreferences;
    if (prefInstance === null) {
      return;
    }
    const rawText: string = JSON.stringify(this.taskList);
    prefInstance.put(KEY_TODO_TASKS, rawText).then((): Promise<void> => {
      return prefInstance.flush();
    }).catch((error: BusinessError) => {
      hilog.error(LOG_DOMAIN, LOG_TAG, 'persist tasks failed: %{public}s', error.message ?? '');
    });
  }

  private refreshView(): void {
    let pendingTotal = 0;
    let doneTotal = 0;
    for (let index = 0; index < this.taskList.length; index++) {
      if (this.taskList[index].isDone) {
        doneTotal++;
      } else {
        pendingTotal++;
      }
    }
    this.pendingCount = pendingTotal;
    this.doneCount = doneTotal;
    const visibleList: TodoTask[] = [];
    for (let index = 0; index < this.taskList.length; index++) {
      const current: TodoTask = this.taskList[index];
      if (this.filterType === TodoFilter.ALL
        || (this.filterType === TodoFilter.ACTIVE && !current.isDone)
        || (this.filterType === TodoFilter.DONE && current.isDone)) {
        visibleList.push(current);
      }
    }
    this.visibleTasks = visibleList;
  }

  private setFilter(filter: TodoFilter): void {
    if (this.filterType === filter) {
      return;
    }
    this.filterType = filter;
    this.refreshView();
  }

  private addTask(): void {
    const trimmedTitle: string = this.inputText.trim();
    if (trimmedTitle.length === 0) {
      return;
    }
    const reminderTime: number = this.newTaskReminderTime;
    const newTask: TodoTask = new TodoTask(nextTodoId(this.taskList), trimmedTitle, false,
      Date.now(), reminderTime, 0, this.newTaskNote);
    const updatedList: TodoTask[] = [];
    updatedList.push(newTask);
    for (let index = 0; index < this.taskList.length; index++) {
      updatedList.push(this.taskList[index]);
    }
    this.taskList = updatedList;
    this.inputText = '';
    this.newTaskReminderTime = 0;
    this.newTaskNote = '';
    this.refreshView();
    this.persistTasks();
    this.scheduleReminderForTask(newTask);
  }

  private toggleTask(task: TodoTask): void {
    const updatedList: TodoTask[] = [];
    let toggledTask: TodoTask | null = null;
    for (let index = 0; index < this.taskList.length; index++) {
      const current: TodoTask = this.taskList[index];
      if (current.id === task.id) {
        toggledTask = new TodoTask(current.id, current.title, !current.isDone, current.createTime,
          current.reminderTime, 0, current.note);
        updatedList.push(toggledTask);
      } else {
        updatedList.push(current);
      }
    }
    this.taskList = updatedList;
    this.refreshView();
    this.persistTasks();
    if (toggledTask === null) {
      return;
    }
    if (toggledTask.isDone) {
      this.cancelTaskReminder(task);
    } else {
      this.scheduleReminderForTask(toggledTask);
    }
  }

  private deleteTask(task: TodoTask): void {
    const updatedList: TodoTask[] = [];
    for (let index = 0; index < this.taskList.length; index++) {
      if (this.taskList[index].id !== task.id) {
        updatedList.push(this.taskList[index]);
      }
    }
    this.taskList = updatedList;
    this.refreshView();
    this.persistTasks();
    this.cancelTaskReminder(task);
  }

  private clearDoneTasks(): void {
    const updatedList: TodoTask[] = [];
    for (let index = 0; index < this.taskList.length; index++) {
      if (!this.taskList[index].isDone) {
        updatedList.push(this.taskList[index]);
      }
    }
    this.taskList = updatedList;
    this.refreshView();
    this.persistTasks();
  }

  private async repairCalendarReminders(): Promise<void> {
    const context = AppContextHolder.getContext();
    if (context === null) {
      return;
    }
    let repairedCount = 0;
    for (let index = 0; index < this.taskList.length; index++) {
      const task: TodoTask = this.taskList[index];
      if (task.isDone || task.reminderTime <= Date.now() || task.reminderId > 0) {
        continue;
      }
      const eventId: number = await CalendarReminderHelper.addReminder(context, task.title, task.reminderTime);
      if (eventId > 0) {
        task.reminderId = eventId;
        repairedCount++;
      } else {
        break;
      }
    }
    if (repairedCount > 0) {
      this.persistTasks();
    }
    hilog.info(LOG_DOMAIN, LOG_TAG, 'repair calendar reminders done, count: %{public}d', repairedCount);
  }

  private async scheduleReminderForTask(task: TodoTask): Promise<void> {
    if (task.reminderTime <= Date.now()) {
      hilog.info(LOG_DOMAIN, LOG_TAG, 'skip scheduling: reminder time already passed, task id: %{public}d', task.id);
      return;
    }
    const context = AppContextHolder.getContext();
    if (context === null) {
      return;
    }
    const granted: boolean = await CalendarReminderHelper.requestPermissions(context);
    if (!granted) {
      hilog.info(LOG_DOMAIN, LOG_TAG, 'calendar permission denied, task id: %{public}d', task.id);
      this.getUIContext().getPromptAction().showToast({ message: '需要日历权限才能设置提醒' });
      return;
    }
    const eventId: number = await CalendarReminderHelper.addReminder(context, task.title, task.reminderTime);
    if (eventId > 0) {
      task.reminderId = eventId;
      this.persistTasks();
    } else {
      this.getUIContext().getPromptAction().showToast({ message: '提醒设置失败，请稍后重试' });
    }
  }

  private cancelTaskReminder(task: TodoTask): void {
    if (task.reminderId <= 0) {
      return;
    }
    const context = AppContextHolder.getContext();
    if (context === null) {
      return;
    }
    const eventId: number = task.reminderId;
    CalendarReminderHelper.removeReminder(context, eventId);
  }

  private showReminderDateTimePicker(): void {
    const nowDate = new Date();
    const selectedDate = new Date(this.newTaskReminderTime > 0 ? this.newTaskReminderTime : nowDate.getTime());
    this.getUIContext().showDatePickerDialog({
      start: new Date(nowDate.getFullYear(), nowDate.getMonth(), nowDate.getDate()),
      end: new Date(nowDate.getFullYear() + 3, 11, 31),
      selected: selectedDate,
      showTime: true,
      useMilitaryTime: true,
      onDateAccept: (value: Date) => {
        this.newTaskReminderTime = value.getTime();
      }
    });
  }

  private openNoteDialog(taskId: number): void {
    let initialNote: string = '';
    if (taskId >= 0) {
      for (let index = 0; index < this.taskList.length; index++) {
        if (this.taskList[index].id === taskId) {
          initialNote = this.taskList[index].note;
          break;
        }
      }
    } else {
      initialNote = this.newTaskNote;
    }
    this.noteEditingTaskId = taskId;
    this.noteDialogText = initialNote;
    this.noteDialogBackup = initialNote;
    this.noteDialogController.open();
  }

  private onNoteDialogConfirm(): void {
    const trimmedNote: string = this.noteDialogText.trim();
    if (this.noteEditingTaskId >= 0) {
      const updatedList: TodoTask[] = [];
      for (let index = 0; index < this.taskList.length; index++) {
        const current: TodoTask = this.taskList[index];
        if (current.id === this.noteEditingTaskId) {
          updatedList.push(new TodoTask(current.id, current.title, current.isDone,
            current.createTime, current.reminderTime, current.reminderId, trimmedNote));
        } else {
          updatedList.push(current);
        }
      }
      this.taskList = updatedList;
      this.refreshView();
      this.persistTasks();
    } else {
      this.newTaskNote = trimmedNote;
    }
    this.noteDialogText = trimmedNote;
  }

  private onNoteDialogCancel(): void {
    this.noteDialogText = this.noteDialogBackup;
  }

  @Builder
  TodoItemRowBuilder(task: TodoTask) {
    Row({ space: 12 }) {
      Checkbox()
        .select(task.isDone)
        .shape(CheckBoxShape.CIRCLE)
        .selectedColor(BRAND_COLOR)
        .width(24)
        .height(24)
        .onChange((value: boolean) => {
          this.toggleTask(task);
        })
      Column({ space: 4 }) {
        if (task.isDone) {
          Text(task.title)
            .fontSize(16)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .fontColor($r('sys.color.ohos_id_color_text_hint'))
            .decoration({
              type: TextDecorationType.LineThrough,
              color: $r('sys.color.ohos_id_color_text_hint')
            })
        } else {
          Text(task.title)
            .fontSize(16)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .fontColor($r('sys.color.ohos_id_color_text_primary'))
        }
        if (task.note.length > 0) {
          Text(task.note)
            .fontSize(13)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .fontColor($r('sys.color.ohos_id_color_text_secondary'))
        }
        if (task.reminderTime > 0) {
          Row({ space: 4 }) {
            SymbolGlyph($r('sys.symbol.clock'))
              .fontSize(14)
              .fontColor([BRAND_COLOR])
            Text(formatReminderTime(task.reminderTime))
              .fontSize(12)
              .fontColor(BRAND_COLOR)
          }
          .alignItems(VerticalAlign.Center)
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .onClick(() => {
        this.openNoteDialog(task.id);
      })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 14, bottom: 14 })
    .borderRadius(12)
    .backgroundColor($r('sys.color.ohos_id_color_card_bg'))
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  DeleteSwipeBuilder(task: TodoTask) {
    Button() {
      SymbolGlyph($r('sys.symbol.trash'))
        .fontSize(20)
        .fontColor([Color.White])
    }
    .width(48)
    .height(48)
    .backgroundColor(DELETE_COLOR)
    .borderRadius(12)
    .margin({ left: 8 })
    .onClick(() => {
      this.deleteTask(task);
    })
  }

  @Builder
  EmptyStateBuilder() {
    Column({ space: 12 }) {
      SymbolGlyph($r('sys.symbol.list_checkmark'))
        .fontSize(64)
        .fontColor([$r('sys.color.ohos_id_color_text_hint')])
      if (this.taskList.length === 0) {
        Text('还没有待办事项')
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('sys.color.ohos_id_color_text_secondary'))
        Text('在上方输入框中添加你的第一个待办吧')
          .fontSize(14)
          .fontColor($r('sys.color.ohos_id_color_text_hint'))
      } else {
        Text('当前筛选条件下没有待办')
          .fontSize(14)
          .fontColor($r('sys.color.ohos_id_color_text_hint'))
      }
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
  }

  build() {
    Column() {
      Column({ space: 4 }) {
        Text('待办事项')
          .fontSize(28)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('sys.color.ohos_id_color_text_primary'))
        Text(`共 ${this.taskList.length} 项 · 待完成 ${this.pendingCount} 项`)
          .fontSize(14)
          .fontColor($r('sys.color.ohos_id_color_text_secondary'))
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 20, right: 20, top: 16, bottom: 12 })

      Row({ space: 12 }) {
        TextInput({ placeholder: '添加新的待办…', text: this.inputText })
          .layoutWeight(1)
          .height(44)
          .borderRadius(22)
          .backgroundColor($r('sys.color.ohos_id_color_card_bg'))
          .placeholderColor($r('sys.color.ohos_id_color_text_hint'))
          .fontColor($r('sys.color.ohos_id_color_text_primary'))
          .onChange((value: string) => {
            this.inputText = value;
          })
          .onSubmit((enterKey: EnterKeyType) => {
            this.addTask();
          })
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.plus'))
            .fontSize(20)
            .fontColor([Color.White])
        }
        .width(44)
        .height(44)
        .backgroundColor(BRAND_COLOR)
        .onClick(() => {
          this.addTask();
        })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .padding({ left: 20, right: 20 })

      Row({ space: 6 }) {
        SymbolGlyph($r('sys.symbol.clock'))
          .fontSize(16)
          .fontColor([$r('sys.color.ohos_id_color_text_secondary')])
        if (this.newTaskReminderTime > 0) {
          Text(`提醒：${formatReminderTime(this.newTaskReminderTime)}`)
            .fontSize(13)
            .fontColor(BRAND_COLOR)
            .onClick(() => {
              this.showReminderDateTimePicker();
            })
          Text('移除')
            .fontSize(13)
            .fontColor($r('sys.color.ohos_id_color_text_secondary'))
            .onClick(() => {
              this.newTaskReminderTime = 0;
            })
        } else {
          Text('设置提醒时间')
            .fontSize(13)
            .fontColor($r('sys.color.ohos_id_color_text_secondary'))
            .onClick(() => {
              this.showReminderDateTimePicker();
            })
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .padding({ left: 20, right: 20, top: 8 })

      Row({ space: 6 }) {
        SymbolGlyph($r('sys.symbol.square_and_pencil'))
          .fontSize(16)
          .fontColor([$r('sys.color.ohos_id_color_text_secondary')])
        if (this.newTaskNote.length > 0) {
          Text(`备注：${this.newTaskNote}`)
            .fontSize(13)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
            .fontColor(BRAND_COLOR)
            .onClick(() => {
              this.openNoteDialog(-1);
            })
          Text('移除')
            .fontSize(13)
            .fontColor($r('sys.color.ohos_id_color_text_secondary'))
            .onClick(() => {
              this.newTaskNote = '';
            })
        } else {
          Text('添加备注')
            .fontSize(13)
            .fontColor($r('sys.color.ohos_id_color_text_secondary'))
            .onClick(() => {
              this.openNoteDialog(-1);
            })
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .padding({ left: 20, right: 20, top: 6 })

      Row({ space: 8 }) {
        TodoFilterChip({
          chipLabel: '全部',
          chipCount: this.taskList.length,
          chipSelected: this.filterType === TodoFilter.ALL,
          chipFilter: TodoFilter.ALL,
          onChipClicked: (filter: TodoFilter): void => {
            this.setFilter(filter);
          }
        })
        TodoFilterChip({
          chipLabel: '待完成',
          chipCount: this.pendingCount,
          chipSelected: this.filterType === TodoFilter.ACTIVE,
          chipFilter: TodoFilter.ACTIVE,
          onChipClicked: (filter: TodoFilter): void => {
            this.setFilter(filter);
          }
        })
        TodoFilterChip({
          chipLabel: '已完成',
          chipCount: this.doneCount,
          chipSelected: this.filterType === TodoFilter.DONE,
          chipFilter: TodoFilter.DONE,
          onChipClicked: (filter: TodoFilter): void => {
            this.setFilter(filter);
          }
        })
        Blank()
        if (this.doneCount > 0) {
          Text('清除已完成')
            .fontSize(13)
            .fontColor($r('sys.color.ohos_id_color_text_secondary'))
            .onClick(() => {
              this.clearDoneTasks();
            })
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .padding({ left: 20, right: 20, top: 12, bottom: 8 })

      if (this.visibleTasks.length === 0) {
        this.EmptyStateBuilder()
      } else {
        List({ space: 10 }) {
          ForEach(this.visibleTasks, (task: TodoTask) => {
            ListItem() {
              this.TodoItemRowBuilder(task)
            }
            .swipeAction({
              end: {
                builder: (): void => {
                  this.DeleteSwipeBuilder(task);
                },
                onAction: (): void => {
                  this.deleteTask(task);
                }
              }
            })
          }, (task: TodoTask): string => `${task.id}-${task.isDone}-${task.note}`)
        }
        .layoutWeight(1)
        .width('100%')
        .padding({ left: 20, right: 20, top: 4, bottom: 16 })
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('sys.color.ohos_id_color_background'))
  }
}
