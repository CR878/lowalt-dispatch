import { router } from '@kit.ArkUI';
import { AlertStore } from '../client/AlertStore';
import { Repository } from '../client/Repository';
import { showPosition } from '../model/show';
import { Task } from '../model/types';
import { BottomNav } from '../view/BottomNav';
import { DroneThumb } from '../view/DroneArt';
import { PageBackdrop } from '../view/PageBackdrop';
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
    Stack() {
      PageBackdrop()
      Column() {
        TopBar({ title: '', showBack: true })
        Column() {
          Text('任务')
            .width('100%')
            .fontSize(28)
            .fontWeight(FontWeight.Bold)
            .fontColor('#0B0F14')
          Text(this.tasks.length === 0 ? '还没有任务单' : String(this.tasks.length) + ' 条任务单')
            .width('100%')
            .fontSize(13)
            .fontColor('#5B6573')
            .margin({ top: 4 })
          Text('任务单')
            .width('100%')
            .fontSize(13)
            .fontColor('#5B6573')
            .margin({ top: 18 })
        }
        .width('100%')
        .padding({ left: 20, right: 20, top: 8, bottom: 8 })
        .alignItems(HorizontalAlign.Start)
        Refresh({ refreshing: $$this.refreshing }) {
          List({ space: 12 }) {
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
                Column() {
                  Text('还没有任务。')
                    .fontSize(16)
                    .fontWeight(FontWeight.Medium)
                    .fontColor('#0B0F14')
                  Text('新建一条之后会出现在这里。')
                    .fontSize(13)
                    .fontColor('#5B6573')
                    .margin({ top: 6 })
                }
                .width('100%')
                .padding(24)
                .backgroundColor('#FFFFFF')
                .border({ width: 1, color: '#E7EBF1' })
                .borderRadius(24)
                .alignItems(HorizontalAlign.Center)
              }
            }
            ForEach(this.tasks, (task: Task) => {
              ListItem() {
                Column() {
                  Row() {
                    DroneThumb({ box: 52 })
                    Column() {
                      Text(task.task_id)
                        .width('100%')
                        .fontSize(16)
                        .fontWeight(FontWeight.Medium)
                        .fontColor('#0B0F14')
                        .maxLines(1)
                      Text(task.provenance.is_simulated ? '任务单标记：仿真' : '任务单标记：非仿真（航线仍可能是仿真）')
                        .fontSize(12)
                        .fontColor('#0B0F14')
                        .backgroundColor(task.provenance.is_simulated ? '#E6FF3B' : '#F3F6FA')
                        .borderRadius(999)
                        .padding({ left: 8, right: 8, top: 2, bottom: 2 })
                        .margin({ top: 6 })
                    }
                    .layoutWeight(1)
                    .margin({ left: 12 })
                    .alignItems(HorizontalAlign.Start)
                    Text('›')
                      .fontSize(20)
                      .fontColor('#5B6573')
                  }
                  .width('100%')
                  .alignItems(VerticalAlign.Center)
                  Row() {
                    Column() {
                      Text('起点')
                        .fontSize(12)
                        .fontColor('#5B6573')
                      Text(showPosition(task.origin))
                        .fontSize(13)
                        .fontColor('#0B0F14')
                        .margin({ top: 2 })
                        .maxLines(2)
                    }
                    .layoutWeight(1)
                    .alignItems(HorizontalAlign.Start)
                    Column() {
                      Text('终点')
                        .fontSize(12)
                        .fontColor('#5B6573')
                      Text(showPosition(task.destination))
                        .fontSize(13)
                        .fontColor('#0B0F14')
                        .margin({ top: 2 })
                        .maxLines(2)
                    }
                    .layoutWeight(1)
                    .alignItems(HorizontalAlign.Start)
                  }
                  .width('100%')
                  .margin({ top: 12 })
                  .padding({ top: 12 })
                  .border({ width: { top: 1 }, color: '#E7EBF1' })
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
          .padding({ left: 16, right: 16, top: 16, bottom: 28 })
        }
        .layoutWeight(1)
        .onRefreshing(() => {
          this.refreshing = true;
          this.reload();
        })

        Column() {
          Button('新建任务')
            .width('100%')
            .height(52)
            .backgroundColor('#E6FF3B')
            .fontColor('#0B0F14')
            .fontSize(16)
            .borderRadius(999)
            .stateStyles({
              pressed: { .backgroundColor('#D3F11F') },
              normal: { .backgroundColor('#E6FF3B') }
            })
            .onClick(() => {
              router.pushUrl({ url: 'pages/TaskCreatePage' });
            })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 8, bottom: 8 })
        BottomNav({ current: 'tasks' })
      }
      .width('100%')
      .height('100%')
    }
    .width('100%')
    .height('100%')
  }
}
