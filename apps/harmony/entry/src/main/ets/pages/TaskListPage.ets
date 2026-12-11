import { router } from '@kit.ArkUI';
import { AlertStore } from '../client/AlertStore';
import { Repository } from '../client/Repository';
import { showPosition } from '../model/show';
import { Task } from '../model/types';
import { BottomNav } from '../view/BottomNav';
import { TopBar } from '../view/TopBar';

@Entry
@Component
struct TaskListPage {
  @State tasks: Task[] = [];
  @State errorText: string = '';
  @State refreshing: boolean = false;

  aboutToAppear(): void {
    this.reload();
  }

  onPageShow(): void {
    this.reload();
  }

  private reload(): void {
    this.errorText = '';
    Repository.get().listTasks().then((tasks: Task[]) => {
      this.tasks = tasks;
      this.refreshing = false;
    }).catch((err: Object) => {
      this.errorText = AlertStore.recordFromError('任务列表', err);
      this.refreshing = false;
    });
  }

  build() {
    Column() {
        TopBar({ title: '任务列表', showBack: true })
        Refresh({ refreshing: $$this.refreshing }) {
          List({ space: 10 }) {
            if (this.errorText.length > 0) {
              ListItem() {
                Text(this.errorText)
                  .fontSize(13)
                  .fontColor('#B42318')
                  .padding(12)
                  .backgroundColor('#E6FFF0F0')
                  .borderRadius(10)
              }
            }
            if (this.tasks.length === 0 && this.errorText.length === 0) {
              ListItem() {
                Text('还没有任务。')
                  .fontSize(14)
                  .fontColor('#5B6573')
                  .padding(12)
              }
            }
            ForEach(this.tasks, (task: Task) => {
              ListItem() {
                Column() {
                  Text(task.task_id)
                    .fontSize(16)
                    .fontWeight(FontWeight.Medium)
                  Text('起点 ' + showPosition(task.origin))
                    .fontSize(12)
                    .fontColor('#5B6573')
                    .margin({ top: 4 })
                  Text('终点 ' + showPosition(task.destination))
                    .fontSize(12)
                    .fontColor('#5B6573')
                    .margin({ top: 2 })
                  Text(task.provenance.is_simulated ? '任务单标记：仿真' : '任务单标记：非仿真（航线仍可能是仿真）')
                    .fontSize(12)
                    .fontColor('#0B0F14')
                    .backgroundColor(task.provenance.is_simulated ? '#E6FF3B' : '#F3F6FA')
                    .borderRadius(999)
                    .padding({ left: 8, right: 8, top: 2, bottom: 2 })
                    .margin({ top: 8 })
                }
                .width('100%')
                .padding(14)
                .backgroundColor('#FFFFFF')
                .border({ width: 1, color: '#E7EBF1' })
                .borderRadius(24)
                .shadow({ radius: 28, color: '#120B0F14', offsetX: 0, offsetY: 10 })
                .alignItems(HorizontalAlign.Start)
                .stateStyles({
                  pressed: { .opacity(0.72) },
                  normal: { .opacity(1) }
                })
                .onClick(() => {
                  router.pushUrl({
                    url: 'pages/TaskDetailPage',
                    params: { taskId: task.task_id }
                  });
                })
              }
            }, (task: Task) => task.task_id)
          }
          .width('100%')
          .height('100%')
          .padding(16)
        }
        .layoutWeight(1)
        .onRefreshing(() => {
          this.refreshing = true;
          this.reload();
        })

        Button('新建任务')
          .width('90%')
          .height(44)
          .margin({ bottom: 16 })
          .backgroundColor('#E6FF3B')
          .fontColor('#0B0F14')
          .borderRadius(999)
          .stateStyles({
            pressed: { .backgroundColor('#D3F11F') },
            normal: { .backgroundColor('#E6FF3B') }
          })
          .onClick(() => {
            router.pushUrl({ url: 'pages/TaskCreatePage' });
          })
        BottomNav({ current: 'tasks' })
      }
      .width('100%')
      .height('100%')
      .backgroundColor('#F3F6FA')
  }
}
