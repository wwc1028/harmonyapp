import { hilog } from '@kit.PerformanceAnalysisKit';
import { TodoTask, TodoFilter, formatReminderTime } from '../model/TodoTask';
import { AppContextHolder } from '../common/AppContextHolder';
import { CalendarReminderHelper } from '../common/CalendarReminderHelper';
import { TodoStore } from '../common/TodoStore';

const LOG_DOMAIN: number = 0xD100;
const LOG_TAG: string = 'TodoIndex';
const BRAND_COLOR: string = '#007DFF';
const DELETE_COLOR: string = '#E84026';
const CARD_SHADOW_COLOR: string = 'rgba(0, 0, 0, 0.05)';
const BANNER_SHADOW_COLOR: string = 'rgba(0, 101, 255, 0.18)';

@Component
struct TodoFilterChip {
  @Prop chipLabel: string = '';
  @Prop chipCount: number = 0;
  @Prop chipSelected: boolean = false;
  @Prop chipFilter: TodoFilter = TodoFilter.ALL;
  onChipClicked: (filter: TodoFilter) => void = (filter: TodoFilter) => {};

  build() {
    Text(`${this.chipLabel} ${this.chipCount}`)
      .fontSize(13)
      .fontWeight(this.chipSelected ? FontWeight.Bold : FontWeight.Normal)
      .fontColor(this.chipSelected ? Color.White : $r('sys.color.ohos_id_color_text_secondary'))
      .padding({ left: 16, right: 16, top: 8, bottom: 8 })
      .borderRadius(18)
      .backgroundColor(this.chipSelected ? BRAND_COLOR : $r('sys.color.ohos_id_color_sub_background'))
      .animation({ duration: 200, curve: Curve.EaseOut })
      .onClick(() => {
        this.onChipClicked(this.chipFilter);
      })
  }
}


@Entry
@Component
struct Index {
  @StorageLink('todo_task_list') @Watch('onTaskListChanged') taskList: TodoTask[] = [];
  @State visibleTasks: TodoTask[] = [];
  @State filterType: TodoFilter = TodoFilter.ALL;
  @State pendingCount: number = 0;
  @State doneCount: number = 0;
  @State donePercent: number = 0;
  @State todayLabel: string = '';
  private listScroller: Scroller = new Scroller();
  navPathStack: NavPathStack = new NavPathStack();

  aboutToAppear(): void {
    const weekDays: string[] = ['日', '一', '二', '三', '四', '五', '六'];
    const nowDate = new Date();
    this.todayLabel = `${nowDate.getMonth() + 1}月${nowDate.getDate()}日 星期${weekDays[nowDate.getDay()]}`;
    this.loadTasks().then((): void => {
      this.repairCalendarReminders();
    });
  }

  private async loadTasks(): Promise<void> {
    this.taskList = await TodoStore.loadTasks();
    this.refreshView();
  }

  private persistTasks(): void {
    TodoStore.persistTasks(this.taskList);
  }

  private onTaskListChanged(): void {
    this.refreshView();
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
    const totalCount: number = this.taskList.length;
    this.donePercent = totalCount > 0 ? Math.round(doneTotal * 100 / totalCount) : 0;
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

  private toggleTask(task: TodoTask): void {
    const updatedList: TodoTask[] = [];
    let toggledTask: TodoTask | null = null;
    for (let index = 0; index < this.taskList.length; index++) {
      const current: TodoTask = this.taskList[index];
      if (current.id === task.id) {
        toggledTask = new TodoTask(current.id, current.title, !current.isDone, current.createTime,
          current.reminderTime, 0, current.note);
      } else {
        updatedList.push(current);
      }
    }
    if (toggledTask === null) {
      return;
    }
    if (toggledTask.isDone) {
      updatedList.push(toggledTask);
    } else {
      updatedList.unshift(toggledTask);
    }
    this.taskList = updatedList;
    this.refreshView();
    this.persistTasks();
    if (toggledTask.isDone) {
      this.cancelTaskReminder(task);
      this.scrollListToBottom();
    } else {
      this.scheduleReminderForTask(toggledTask);
    }
  }

  private scrollListToBottom(): void {
    if (this.filterType !== TodoFilter.ALL || this.visibleTasks.length === 0) {
      return;
    }
    setTimeout(() => {
      this.listScroller.scrollToIndex(this.visibleTasks.length - 1, true);
    }, 50);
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
    const eventId: number = await TodoStore.scheduleReminder(task);
    if (eventId > 0) {
      task.reminderId = eventId;
      this.persistTasks();
    } else if (eventId === -1) {
      this.getUIContext().getPromptAction().showToast({ message: '需要日历权限才能设置提醒' });
    } else if (eventId !== -2) {
      this.getUIContext().getPromptAction().showToast({ message: '提醒设置失败，请稍后重试' });
    }
  }

  private cancelTaskReminder(task: TodoTask): void {
    TodoStore.cancelReminder(task);
  }

  @Builder
  ProgressBannerBuilder() {
    Row({ space: 16 }) {
      Column({ space: 6 }) {
        Text('完成进度')
          .fontSize(13)
          .fontColor('rgba(255, 255, 255, 0.85)')
        Row({ space: 2 }) {
          Text(`${this.donePercent}`)
            .fontSize(32)
            .fontWeight(FontWeight.Bold)
            .fontColor(Color.White)
          Text('%')
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor('rgba(255, 255, 255, 0.85)')
            .margin({ bottom: 5 })
        }
        .alignItems(VerticalAlign.Bottom)
        Text(`待完成 ${this.pendingCount} 项 · 已完成 ${this.doneCount} 项`)
          .fontSize(12)
          .fontColor('rgba(255, 255, 255, 0.8)')
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Stack() {
        Progress({ value: this.donePercent, total: 100, type: ProgressType.Ring })
          .width(64)
          .height(64)
          .color(Color.White)
          .backgroundColor('rgba(255, 255, 255, 0.25)')
          .style({ strokeWidth: 6 })
        if (this.donePercent >= 100) {
          SymbolGlyph($r('sys.symbol.checkmark'))
            .fontSize(26)
            .fontColor([Color.White])
        }
      }
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 18, bottom: 18 })
    .borderRadius(20)
    .linearGradient({
      angle: 160,
      colors: [['#5B9BFF', 0], ['#007DFF', 0.55], ['#0A5BD3', 1]]
    })
    .shadow({ radius: 16, color: BANNER_SHADOW_COLOR, offsetY: 8 })
  }

  @Builder
  TodoItemRowBuilder(task: TodoTask) {
    Row({ space: 12 }) {
      Checkbox()
        .select(task.isDone)
        .shape(CheckBoxShape.CIRCLE)
        .selectedColor(BRAND_COLOR)
        .width(22)
        .height(22)
        .onChange((value: boolean) => {
          this.toggleTask(task);
        })
      Column({ space: 5 }) {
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
            .fontWeight(FontWeight.Medium)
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
              .fontSize(12)
              .fontColor([BRAND_COLOR])
            Text(formatReminderTime(task.reminderTime))
              .fontSize(12)
              .fontColor(BRAND_COLOR)
          }
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          .borderRadius(10)
          .backgroundColor('#1A007DFF')
          .alignItems(VerticalAlign.Center)
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .onClick(() => {
        this.navPathStack.pushPathByName('todoDetail', task.id);
      })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 14, bottom: 14 })
    .borderRadius(16)
    .backgroundColor($r('sys.color.ohos_id_color_card_bg'))
    .alignItems(VerticalAlign.Center)
    .shadow({ radius: 8, color: CARD_SHADOW_COLOR, offsetY: 2 })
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
    .borderRadius(14)
    .margin({ left: 8 })
    .onClick(() => {
      this.deleteTask(task);
    })
  }

  @Builder
  EmptyStateBuilder() {
    Column({ space: 14 }) {
      Column() {
        SymbolGlyph($r('sys.symbol.list_checkmark'))
          .fontSize(42)
          .fontColor([BRAND_COLOR])
      }
      .width(88)
      .height(88)
      .borderRadius(44)
      .justifyContent(FlexAlign.Center)
      .backgroundColor($r('sys.color.ohos_id_color_sub_background'))
      if (this.taskList.length === 0) {
        Text('还没有待办事项')
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('sys.color.ohos_id_color_text_secondary'))
        Text('点击右上角 + 添加你的第一个待办吧')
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
    Navigation(this.navPathStack) {
      Column() {
      Row() {
        Column({ space: 3 }) {
          Text('待办清单')
            .fontSize(30)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('sys.color.ohos_id_color_text_primary'))
          if (this.todayLabel.length > 0) {
            Text(this.todayLabel)
              .fontSize(13)
              .fontColor($r('sys.color.ohos_id_color_text_secondary'))
          }
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.plus'))
            .fontSize(22)
            .fontColor([Color.White])
        }
        .width(46)
        .height(46)
        .backgroundColor(BRAND_COLOR)
        .shadow({ radius: 12, color: 'rgba(0, 125, 255, 0.3)', offsetY: 5 })
        .onClick(() => {
          this.navPathStack.pushPathByName('todoCreate', '');
        })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .padding({ top: 20, bottom: 14 })

      this.ProgressBannerBuilder()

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
          Row({ space: 4 }) {
            SymbolGlyph($r('sys.symbol.trash'))
              .fontSize(13)
              .fontColor([$r('sys.color.ohos_id_color_text_secondary')])
            Text('清除已完成')
              .fontSize(13)
              .fontColor($r('sys.color.ohos_id_color_text_secondary'))
          }
          .padding({ left: 10, right: 10, top: 6, bottom: 6 })
          .borderRadius(14)
          .backgroundColor($r('sys.color.ohos_id_color_sub_background'))
          .alignItems(VerticalAlign.Center)
          .onClick(() => {
            this.clearDoneTasks();
          })
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .padding({ top: 14, bottom: 10 })

      if (this.visibleTasks.length === 0) {
        this.EmptyStateBuilder()
      } else {
        List({ space: 12, scroller: this.listScroller }) {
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
        .padding({ top: 2, bottom: 16 })
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
      }
    }
    .width('100%')
    .height('100%')
    .padding({ left: 20, right: 20 })
    }
    .hideTitleBar(true)
    .width('100%')
    .height('100%')
    .backgroundColor($r('sys.color.ohos_id_color_background'))
  }
}
