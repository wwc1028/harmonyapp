import { hilog } from '@kit.PerformanceAnalysisKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { TodoTask, formatReminderTime } from '../model/TodoTask';
import { TodoStore } from '../common/TodoStore';

const LOG_DOMAIN: number = 0xD100;
const LOG_TAG: string = 'TodoDetail';
const BRAND_COLOR: string = '#007DFF';
const DELETE_COLOR: string = '#E84026';
const CARD_SHADOW_COLOR: string = 'rgba(0, 0, 0, 0.05)';
const BUTTON_SHADOW_COLOR: string = 'rgba(0, 125, 255, 0.28)';

@Builder
export function todoDetailBuilder(): void {
  TodoDetail()
}

@Component
struct TodoDetail {
  @StorageLink('todo_task_list') taskList: TodoTask[] = [];
  @State taskLoaded: boolean = false;
  @State taskTitle: string = '';
  @State taskDone: boolean = false;
  @State taskCreateTime: number = 0;
  @State noteText: string = '';
  @State reminderTime: number = 0;
  private taskId: number = -1;
  private reminderId: number = 0;
  navPathStack: NavPathStack = new NavPathStack();

  private loadTaskFromStore(): boolean {
    for (let index = 0; index < this.taskList.length; index++) {
      const current: TodoTask = this.taskList[index];
      if (current.id === this.taskId) {
        this.taskTitle = current.title;
        this.taskDone = current.isDone;
        this.taskCreateTime = current.createTime;
        this.noteText = current.note;
        this.reminderTime = current.reminderTime;
        this.reminderId = current.reminderId;
        this.taskLoaded = true;
        return true;
      }
    }
    this.taskLoaded = false;
    return false;
  }

  private showReminderPicker(): void {
    const nowDate = new Date();
    const selectedDate = new Date(this.reminderTime > 0 ? this.reminderTime : nowDate.getTime());
    this.getUIContext().showDatePickerDialog({
      start: new Date(nowDate.getFullYear(), nowDate.getMonth(), nowDate.getDate()),
      end: new Date(nowDate.getFullYear() + 3, 11, 31),
      selected: selectedDate,
      showTime: true,
      useMilitaryTime: true,
      onDateAccept: (value: Date) => {
        this.reminderTime = value.getTime();
      }
    });
  }

  private findTaskById(): TodoTask | null {
    for (let index = 0; index < this.taskList.length; index++) {
      if (this.taskList[index].id === this.taskId) {
        return this.taskList[index];
      }
    }
    return null;
  }

  private saveChanges(): void {
    const oldTask: TodoTask | null = this.findTaskById();
    if (oldTask === null) {
      this.navPathStack.pop();
      return;
    }
    if (oldTask.isDone && this.reminderTime > Date.now() && this.reminderTime !== oldTask.reminderTime) {
      this.applyChanges(oldTask, true);
      return;
    }
    this.applyChanges(oldTask, false);
  }

  private applyChanges(oldTask: TodoTask, restartTask: boolean): void {
    const newDone: boolean = restartTask ? false : oldTask.isDone;
    const updatedList: TodoTask[] = [];
    let newTask: TodoTask | null = null;
    for (let index = 0; index < this.taskList.length; index++) {
      const current: TodoTask = this.taskList[index];
      if (current.id === this.taskId) {
        newTask = new TodoTask(current.id, current.title, newDone, current.createTime,
          this.reminderTime, current.reminderId, this.noteText.trim());
        updatedList.push(newTask);
      } else {
        updatedList.push(current);
      }
    }
    if (newTask === null) {
      this.navPathStack.pop();
      return;
    }
    this.taskList = updatedList;
    TodoStore.persistTasks(updatedList);
    this.applyReminderChange(oldTask, newTask, restartTask);
    if (restartTask) {
      this.getUIContext().getPromptAction().showToast({ message: '待办已重新开始' });
    }
    this.navPathStack.pop();
  }

  private applyReminderChange(oldTask: TodoTask, newTask: TodoTask, restartTask: boolean): void {
    if (newTask.reminderTime === oldTask.reminderTime && !restartTask) {
      return;
    }
    TodoStore.cancelReminder(oldTask);
    newTask.reminderId = 0;
    if (newTask.isDone || newTask.reminderTime <= Date.now()) {
      TodoStore.persistTasks(this.taskList);
      return;
    }
    const promptAction = this.getUIContext().getPromptAction();
    TodoStore.scheduleReminder(newTask).then((eventId: number) => {
      if (eventId > 0) {
        newTask.reminderId = eventId;
      }
      TodoStore.persistTasks(this.taskList);
      if (eventId === -1) {
        promptAction.showToast({ message: '需要日历权限才能设置提醒' });
      } else if (eventId <= 0 && eventId !== -2) {
        promptAction.showToast({ message: '提醒设置失败，请稍后重试' });
      }
    }).catch((error: BusinessError) => {
      hilog.error(LOG_DOMAIN, LOG_TAG, 'schedule reminder failed: %{public}s', error.message ?? '');
    });
  }

  @Builder
  SectionLabelBuilder(sectionTitle: string) {
    Text(sectionTitle)
      .fontSize(13)
      .fontWeight(FontWeight.Medium)
      .fontColor($r('sys.color.ohos_id_color_text_secondary'))
  }

  @Builder
  TitleCardBuilder() {
    Column({ space: 10 }) {
      Text(this.taskDone ? '已完成' : '进行中')
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.taskDone ? $r('sys.color.ohos_id_color_text_hint') : BRAND_COLOR)
        .padding({ left: 12, right: 12, top: 4, bottom: 4 })
        .borderRadius(12)
        .backgroundColor(this.taskDone ? $r('sys.color.ohos_id_color_sub_background') : '#1A007DFF')
      if (this.taskDone) {
        Text(this.taskTitle)
          .fontSize(24)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('sys.color.ohos_id_color_text_hint'))
          .decoration({
            type: TextDecorationType.LineThrough,
            color: $r('sys.color.ohos_id_color_text_hint')
          })
      } else {
        Text(this.taskTitle)
          .fontSize(24)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('sys.color.ohos_id_color_text_primary'))
      }
      if (this.taskCreateTime > 0) {
        Text(`创建于 ${formatReminderTime(this.taskCreateTime)}`)
          .fontSize(13)
          .fontColor($r('sys.color.ohos_id_color_text_secondary'))
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(18)
    .borderRadius(16)
    .backgroundColor($r('sys.color.ohos_id_color_card_bg'))
    .shadow({ radius: 8, color: CARD_SHADOW_COLOR, offsetY: 2 })
  }

  @Builder
  NoteCardBuilder() {
    Column({ space: 10 }) {
      this.SectionLabelBuilder('备注')
      TextArea({ text: this.noteText, placeholder: '输入备注内容（可选）' })
        .height(110)
        .maxLength(200)
        .fontSize(15)
        .fontColor($r('sys.color.ohos_id_color_text_primary'))
        .placeholderColor($r('sys.color.ohos_id_color_text_hint'))
        .backgroundColor($r('sys.color.ohos_id_color_sub_background'))
        .borderRadius(12)
        .padding(14)
        .onChange((value: string) => {
          this.noteText = value;
        })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(18)
    .borderRadius(16)
    .backgroundColor($r('sys.color.ohos_id_color_card_bg'))
    .shadow({ radius: 8, color: CARD_SHADOW_COLOR, offsetY: 2 })
  }

  @Builder
  ReminderCardBuilder() {
    Column({ space: 12 }) {
      this.SectionLabelBuilder('提醒时间')
      if (this.reminderTime > 0) {
        Row({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.clock'))
            .fontSize(18)
            .fontColor([BRAND_COLOR])
          Text(formatReminderTime(this.reminderTime))
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor(BRAND_COLOR)
            .layoutWeight(1)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      } else {
        Row({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.clock'))
            .fontSize(18)
            .fontColor([$r('sys.color.ohos_id_color_text_hint')])
          Text('未设置提醒')
            .fontSize(16)
            .fontColor($r('sys.color.ohos_id_color_text_hint'))
            .layoutWeight(1)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }
      Row({ space: 10 }) {
        Button(this.reminderTime > 0 ? '修改时间' : '设置提醒时间')
          .layoutWeight(1)
          .height(40)
          .fontSize(14)
          .fontColor(Color.White)
          .backgroundColor(BRAND_COLOR)
          .borderRadius(20)
          .onClick(() => {
            this.showReminderPicker();
          })
        if (this.reminderTime > 0) {
          Button('移除提醒')
            .layoutWeight(1)
            .height(40)
            .fontSize(14)
            .fontColor(DELETE_COLOR)
            .backgroundColor($r('sys.color.ohos_id_color_sub_background'))
            .borderRadius(20)
            .onClick(() => {
              this.reminderTime = 0;
            })
        }
      }
      .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(18)
    .borderRadius(16)
    .backgroundColor($r('sys.color.ohos_id_color_card_bg'))
    .shadow({ radius: 8, color: CARD_SHADOW_COLOR, offsetY: 2 })
  }

  build() {
    NavDestination() {
      if (this.taskLoaded) {
        Scroll() {
          Column({ space: 14 }) {
            this.TitleCardBuilder()
            this.NoteCardBuilder()
            this.ReminderCardBuilder()
            Button('保存修改')
              .width('100%')
              .height(48)
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
              .backgroundColor(BRAND_COLOR)
              .borderRadius(24)
              .margin({ top: 8 })
              .shadow({ radius: 12, color: BUTTON_SHADOW_COLOR, offsetY: 5 })
              .onClick(() => {
                this.saveChanges();
              })
          }
          .width('100%')
          .padding(20)
        }
        .width('100%')
        .height('100%')
        .align(Alignment.Top)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
      } else {
        Column({ space: 14 }) {
          Column() {
            SymbolGlyph($r('sys.symbol.exclamationmark_circle'))
              .fontSize(40)
              .fontColor([$r('sys.color.ohos_id_color_text_hint')])
          }
          .width(88)
          .height(88)
          .borderRadius(44)
          .justifyContent(FlexAlign.Center)
          .backgroundColor($r('sys.color.ohos_id_color_sub_background'))
          Text('待办不存在或已被删除')
            .fontSize(15)
            .fontColor($r('sys.color.ohos_id_color_text_secondary'))
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
      }
    }
    .title('待办详情')
    .backgroundColor($r('sys.color.ohos_id_color_background'))
    .onReady((ctx: NavDestinationContext) => {
      this.navPathStack = ctx.pathStack;
      const routeParam: number = ctx.pathInfo.param as number;
      if (routeParam >= 0) {
        this.taskId = routeParam;
      }
      if (!this.loadTaskFromStore()) {
        this.getUIContext().getPromptAction().showToast({ message: '待办不存在或已被删除' });
      }
    })
  }
}
