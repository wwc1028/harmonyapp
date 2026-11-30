import { TodoTask, nextTodoId, formatReminderTime } from '../model/TodoTask';
import { TodoStore } from '../common/TodoStore';

const BRAND_COLOR: string = '#007DFF';
const DELETE_COLOR: string = '#E84026';
const CARD_SHADOW_COLOR: string = 'rgba(0, 0, 0, 0.05)';
const BUTTON_SHADOW_COLOR: string = 'rgba(0, 125, 255, 0.28)';

@Builder
export function todoCreateBuilder(): void {
  TodoCreate()
}

@Component
struct TodoCreate {
  @StorageLink('todo_task_list') taskList: TodoTask[] = [];
  @State titleText: string = '';
  @State noteText: string = '';
  @State reminderTime: number = 0;
  navPathStack: NavPathStack = new NavPathStack();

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

  private addNewTask(): void {
    const trimmedTitle: string = this.titleText.trim();
    if (trimmedTitle.length === 0) {
      this.getUIContext().getPromptAction().showToast({ message: '请输入待办标题' });
      return;
    }
    const newTask: TodoTask = new TodoTask(nextTodoId(this.taskList), trimmedTitle, false,
      Date.now(), this.reminderTime, 0, this.noteText.trim());
    const updatedList: TodoTask[] = [];
    updatedList.push(newTask);
    for (let index = 0; index < this.taskList.length; index++) {
      updatedList.push(this.taskList[index]);
    }
    this.taskList = updatedList;
    TodoStore.persistTasks(updatedList);
    const promptAction = this.getUIContext().getPromptAction();
    if (newTask.reminderTime > Date.now()) {
      TodoStore.scheduleReminder(newTask).then((eventId: number) => {
        if (eventId > 0) {
          newTask.reminderId = eventId;
          TodoStore.persistTasks(this.taskList);
        } else if (eventId === -1) {
          promptAction.showToast({ message: '需要日历权限才能设置提醒' });
        } else if (eventId !== -2) {
          promptAction.showToast({ message: '提醒设置失败，请稍后重试' });
        }
      });
    }
    this.navPathStack.pop();
  }

  @Builder
  SectionLabelBuilder(sectionTitle: string) {
    Text(sectionTitle)
      .fontSize(13)
      .fontWeight(FontWeight.Medium)
      .fontColor($r('sys.color.ohos_id_color_text_secondary'))
  }

  build() {
    NavDestination() {
      Scroll() {
        Column({ space: 14 }) {
          Column({ space: 10 }) {
            this.SectionLabelBuilder('标题')
            TextInput({ placeholder: '输入待办标题', text: this.titleText })
              .height(46)
              .fontSize(15)
              .fontColor($r('sys.color.ohos_id_color_text_primary'))
              .placeholderColor($r('sys.color.ohos_id_color_text_hint'))
              .backgroundColor($r('sys.color.ohos_id_color_sub_background'))
              .borderRadius(12)
              .padding({ left: 14, right: 14 })
              .onChange((value: string) => {
                this.titleText = value;
              })
              .onSubmit((enterKey: EnterKeyType) => {
                this.addNewTask();
              })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding(18)
          .borderRadius(16)
          .backgroundColor($r('sys.color.ohos_id_color_card_bg'))
          .shadow({ radius: 8, color: CARD_SHADOW_COLOR, offsetY: 2 })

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

          Button('添加待办')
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
              this.addNewTask();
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
    }
    .title('新建待办')
    .backgroundColor($r('sys.color.ohos_id_color_background'))
    .onReady((ctx: NavDestinationContext) => {
      this.navPathStack = ctx.pathStack;
    })
  }
}
