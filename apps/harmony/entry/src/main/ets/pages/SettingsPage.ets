import { AlertStore } from '../client/AlertStore';
import { AssistantClient } from '../client/AssistantClient';
import { HttpDataSource } from '../client/HttpDataSource';
import { Repository } from '../client/Repository';
import { AppSettings, DEFAULT_API_BASE, DEFAULT_ASSISTANT_BASE, SettingsStore } from '../client/SettingsStore';
import { AssistantHealth } from '../model/assistant_types';
import { Health } from '../model/types';
import { BottomNav } from '../view/BottomNav';
import { DroneThumb } from '../view/DroneArt';
import { PageBackdrop } from '../view/PageBackdrop';
import { TopBar } from '../view/TopBar';

@Entry
@Component
struct SettingsPage {
  @State mode: string = 'mock';
  @State apiBase: string = DEFAULT_API_BASE;
  @State assistantBase: string = DEFAULT_ASSISTANT_BASE;
  @StorageLink('bg3dEnabled') bg3dEnabled: boolean = true;
  @State message: string = '';
  @State errorText: string = '';
  @State testing: boolean = false;
  @State testingAssistant: boolean = false;

  aboutToAppear(): void {
    const settings = SettingsStore.load();
    this.mode = settings.mode;
    this.apiBase = settings.apiBase === DEFAULT_API_BASE ? '' : settings.apiBase;
    this.assistantBase = settings.assistantBase === DEFAULT_ASSISTANT_BASE ? '' : settings.assistantBase;
    SettingsStore.publish(settings);
  }

  private save(): void {
    const previous = SettingsStore.load();
    const settings = new AppSettings();
    settings.mode = this.mode === 'http' ? 'http' : 'mock';
    settings.apiBase = this.apiBase.trim().length === 0 ? DEFAULT_API_BASE : this.apiBase.trim();
    settings.assistantBase = this.assistantBase.trim().length === 0 ? DEFAULT_ASSISTANT_BASE : this.assistantBase.trim();
    settings.bg3dEnabled = this.bg3dEnabled;
    const sourceChanged = previous.mode !== settings.mode || previous.apiBase !== settings.apiBase;
    SettingsStore.save(settings);
    if (sourceChanged) {
      Repository.invalidate();
    }
    this.apiBase = settings.apiBase === DEFAULT_API_BASE ? '' : settings.apiBase;
    this.assistantBase = settings.assistantBase === DEFAULT_ASSISTANT_BASE ? '' : settings.assistantBase;
    this.errorText = '';
    this.message = '已保存。';
  }

  private testConnection(): void {
    this.testing = true;
    this.message = '';
    this.errorText = '';
    let source: HttpDataSource;
    try {
      source = new HttpDataSource(this.apiBase);
    } catch (err) {
      this.errorText = AlertStore.recordFromError('测试连接', err as Object);
      this.testing = false;
      return;
    }
    source.getHealth().then((health: Health) => {
      this.testing = false;
      this.message = health.status === 'ok' ? '已连通。' : '已连通，服务状态：' + health.status;
      if (health.status === 'degraded') {
        AlertStore.add('health_degraded', '服务降级', '测试连接时 /health 为 degraded。' + health.storage_note, '设置');
      }
    }).catch((err: Object) => {
      this.testing = false;
      this.errorText = AlertStore.recordFromError('测试连接', err);
    });
  }

  private testAssistant(): void {
    this.testingAssistant = true;
    this.message = '';
    this.errorText = '';
    let client: AssistantClient;
    try {
      client = new AssistantClient(this.assistantBase);
    } catch (err) {
      this.errorText = AlertStore.recordFromError('测试助手', err as Object);
      this.testingAssistant = false;
      return;
    }
    client.health().then((health: AssistantHealth) => {
      this.testingAssistant = false;
      this.message = '助手已连通。';
    }).catch((err: Object) => {
      this.testingAssistant = false;
      this.errorText = AlertStore.recordFromError('测试助手', err);
    });
  }

  @Builder
  sourceRow(value: string, label: string) {
    Row() {
      Radio({ value: value, group: 'source' })
        .checked(this.mode === value)
        .radioStyle({ checkedBackgroundColor: '#0B0F14' })
        .onChange((on: boolean) => {
          if (on) {
            this.mode = value;
          }
        })
      Text(label)
        .fontSize(15)
        .fontColor('#0B0F14')
        .margin({ left: 8 })
        .layoutWeight(1)
    }
    .width('100%')
    .height(48)
    .padding({ left: 12, right: 12 })
    .margin({ top: value === 'http' ? 8 : 0 })
    .backgroundColor(this.mode === value ? '#E6FF3B' : '#F3F6FA')
    .borderRadius(18)
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.mode = value;
    })
  }

  build() {
    Stack() {
      PageBackdrop()
      Column() {
        TopBar({ title: '', showBack: true })
        Scroll() {
          Column() {
            Text('设置')
              .width('100%')
              .fontSize(28)
              .fontWeight(FontWeight.Bold)
              .fontColor('#0B0F14')
            Text('画面、数据和连接')
              .width('100%')
              .fontSize(13)
              .fontColor('#5B6573')
              .margin({ top: 4, bottom: 16 })
            Column() {
              Row() {
                DroneThumb({ box: 52 })
                Column() {
                  Text('首页无人机画面')
                    .fontSize(16)
                    .fontWeight(FontWeight.Medium)
                    .fontColor('#0B0F14')
                  Text('在浅色天空上显示无人机。关掉后只留天空。')
                    .fontSize(13)
                    .fontColor('#5B6573')
                    .margin({ top: 4 })
                }
                .layoutWeight(1)
                .margin({ left: 12, right: 8 })
                .alignItems(HorizontalAlign.Start)
                Toggle({ type: ToggleType.Switch, isOn: this.bg3dEnabled })
                  .selectedColor('#E6FF3B')
                  .switchPointColor('#0B0F14')
                  .onChange((isOn: boolean) => {
                    this.bg3dEnabled = isOn;
                    SettingsStore.setBg3dEnabled(isOn);
                  })
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)
            }
            .width('100%')
            .padding(14)
            .margin({ bottom: 12 })
            .backgroundColor('#FFFFFF')
            .border({ width: 1, color: '#E7EBF1' })
            .borderRadius(24)
            .shadow({ radius: 28, color: '#120B0F14', offsetX: 0, offsetY: 10 })
            .alignItems(HorizontalAlign.Start)

            Text('数据源')
              .fontSize(13)
              .fontColor('#5B6573')
              .margin({ bottom: 8 })
            Column() {
              this.sourceRow('mock', '本地示例')
              this.sourceRow('http', '真实接口')
            }
            .width('100%')
            .padding(14)
            .margin({ bottom: 16 })
            .backgroundColor('#FFFFFF')
            .border({ width: 1, color: '#E7EBF1' })
            .borderRadius(24)
            .shadow({ radius: 28, color: '#120B0F14', offsetX: 0, offsetY: 10 })
            .alignItems(HorizontalAlign.Start)

            Text('服务地址')
              .fontSize(13)
              .fontColor('#5B6573')
              .margin({ bottom: 8 })
            Column() {
              Text('填手机实际能访问的地址。留空则用默认地址。')
                .fontSize(13)
                .fontColor('#5B6573')
              TextInput({ text: this.apiBase, placeholder: '默认地址' })
                .width('100%')
                .height(44)
                .margin({ top: 8 })
                .backgroundColor('#F3F6FA')
                .borderRadius(18)
                .onChange((value: string) => {
                  this.apiBase = value;
                })
              Text('测试连接只检查这个地址能不能打开，不代表已经在飞。')
                .fontSize(12)
                .fontColor('#5B6573')
                .margin({ top: 8 })
              Button(this.testing ? '正在测试…' : '测试连接')
                .width('100%')
                .height(44)
                .margin({ top: 12 })
                .backgroundColor('#FFFFFF')
                .fontColor('#0B0F14')
                .border({ width: 1, color: '#E7EBF1' })
                .borderRadius(999)
                .enabled(!this.testing)
                .stateStyles({
                  pressed: { .opacity(0.72) },
                  normal: { .opacity(1) }
                })
                .onClick(() => {
                  this.testConnection();
                })
            }
            .width('100%')
            .padding(14)
            .margin({ bottom: 16 })
            .backgroundColor('#FFFFFF')
            .border({ width: 1, color: '#E7EBF1' })
            .borderRadius(24)
            .shadow({ radius: 28, color: '#120B0F14', offsetX: 0, offsetY: 10 })
            .alignItems(HorizontalAlign.Start)

            Text('助手地址')
              .fontSize(13)
              .fontColor('#5B6573')
              .margin({ bottom: 8 })
            Column() {
              Text('调度助手单独使用这个地址。连上不代表云端模型已开通。')
                .fontSize(13)
                .fontColor('#5B6573')
              TextInput({ text: this.assistantBase, placeholder: '默认地址' })
                .width('100%')
                .height(44)
                .margin({ top: 8 })
                .backgroundColor('#F3F6FA')
                .borderRadius(18)
                .onChange((value: string) => {
                  this.assistantBase = value;
                })
              Button(this.testingAssistant ? '正在测试助手…' : '测试助手连接')
                .width('100%')
                .height(44)
                .margin({ top: 12 })
                .backgroundColor('#FFFFFF')
                .fontColor('#0B0F14')
                .border({ width: 1, color: '#E7EBF1' })
                .borderRadius(999)
                .enabled(!this.testingAssistant)
                .stateStyles({
                  pressed: { .opacity(0.72) },
                  normal: { .opacity(1) }
                })
                .onClick(() => {
                  this.testAssistant();
                })
            }
            .width('100%')
            .padding(14)
            .backgroundColor('#FFFFFF')
            .border({ width: 1, color: '#E7EBF1' })
            .borderRadius(24)
            .shadow({ radius: 28, color: '#120B0F14', offsetX: 0, offsetY: 10 })
            .alignItems(HorizontalAlign.Start)

            if (this.message.length > 0) {
              Text(this.message)
                .fontSize(13)
                .fontColor('#0B0F14')
                .margin({ top: 12 })
            }
            if (this.errorText.length > 0) {
              Text(this.errorText)
                .fontSize(13)
                .fontColor('#B42318')
                .margin({ top: 12 })
            }
            Text('保存后，首页、任务和地图都会改用所选数据源。测试连接只访问上面的地址。')
              .fontSize(12)
              .fontColor('#5B6573')
              .margin({ top: 12 })
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 8, bottom: 16 })
          .alignItems(HorizontalAlign.Start)
        }
        .layoutWeight(1)
        Column() {
          Button('保存')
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
              this.save();
            })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 8, bottom: 8 })
      BottomNav({ current: 'settings' })
    }
    .width('100%')
    .height('100%')
    }
    .width('100%')
    .height('100%')
  }
}
