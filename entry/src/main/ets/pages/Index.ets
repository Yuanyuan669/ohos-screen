import common from '@ohos.app.ability.common';
import abilityAccessCtrl from '@ohos.abilityAccessCtrl';
import router from '@ohos.router';
import window from '@ohos.window';
import { BusinessError } from '@ohos.base';
import { ImageFormat, RecordOptions, ScreenshotOptions } from '../model/ScreenTypes';
import { CaptureResult, CaptureStats } from '../model/ScreenTypes';
import { NativeScreenService } from '../services/ScreenService';

@Entry
@Component
struct Index {
  @State tab: number = 0;
  @State status: string = '就绪';
  @State stats: string = '';
  @State screenshotScale: number = 2;
  @State imageFormat: ImageFormat = ImageFormat.PNG;
  @State quality: number = 95;
  @State recordProfile: string = '540p';
  private service: NativeScreenService = new NativeScreenService('');
  private timer: number = -1;
  private floatWindow: window.Window | null = null;

  aboutToAppear(): void {
    const ctx = getContext(this) as common.UIAbilityContext;
    this.service = new NativeScreenService(ctx.filesDir);
    abilityAccessCtrl.createAtManager()
      .requestPermissionsFromUser(ctx, ['ohos.permission.MICROPHONE'])
      .catch((e: Error) => {
        console.error('microphone permission failed: ' + e.message);
      });
  }

  aboutToDisappear(): void {
    this.stopTimer();
    this.service.stop();
  }

  private stopTimer(): void {
    if (this.timer >= 0) {
      clearInterval(this.timer);
      this.timer = -1;
    }
  }

  private startTimer(): void {
    this.stopTimer();
    this.timer = setInterval(() => {
      const s: CaptureStats = this.service.getStats();
      this.stats = '帧 ' + s.frames + '  FPS ' + s.fps.toFixed(1) +
        '  ' + s.width + 'x' + s.height;
    }, 500);
  }

  private startPreview(): void {
    const r: CaptureResult = this.service.startPreview(this.recordProfile);
    this.status = r.message;
    if (r.success) {
      this.startTimer();
    }
  }

  private stopPreview(): void {
    this.service.stop();
    this.stopTimer();
    this.status = '已停止';
  }

  private takeScreenshot(): void {
    const opts = new ScreenshotOptions();
    opts.scale = this.screenshotScale;
    opts.format = this.imageFormat;
    opts.quality = this.quality;
    this.service.captureScreenshot(opts).then((r: CaptureResult) => {
      this.status = r.message;
    });
  }

  private async showFloat(): Promise<void> {
    let step = 'create';
    try {
      const ctx = getContext(this) as common.UIAbilityContext;
      if (this.floatWindow !== null) {
        await this.floatWindow.destroyWindow();
        this.floatWindow = null;
      }
      const win = await window.createWindow({
        name: 'floatBall',
        windowType: window.WindowType.TYPE_FLOAT,
        ctx: ctx
      });
      step = 'load';
      await win.loadContent('pages/FloatBall');
      step = 'background';
      win.setWindowBackgroundColor('#00000000');
      step = 'resize';
      await win.resize(120, 120);
      step = 'move';
      await win.moveWindowTo(900, 1200);
      step = 'show';
      await win.showWindow();
      this.floatWindow = win;
      this.status = '悬浮球已显示，长按关闭';
    } catch (e) {
      const err = e as BusinessError;
      this.status = '悬浮球失败[' + step + ']: ' + err.code + ' ' + err.message;
    }
  }

  private startRecord(): void {
    const opts = new RecordOptions();
    opts.profile = this.recordProfile;
    this.service.startRecord(opts).then((r: CaptureResult) => {
      this.status = r.message;
    });
  }

  @Builder
  TabButton(label: string, index: number) {
    Button(label)
      .fontSize(14)
      .fontColor(this.tab === index ? '#FFFFFF' : '#9FB2CC')
      .backgroundColor(this.tab === index ? '#3D7BFF' : '#151D29')
      .height(34)
      .layoutWeight(1)
      .onClick(() => {
        this.tab = index;
      })
  }

  build() {
    Column({ space: 12 }) {
      Text('OhScreen')
        .fontSize(24)
        .fontWeight(FontWeight.Bold)
        .fontColor('#EAF1FB')
        .width('100%')

      Row({ space: 8 }) {
        this.TabButton('截图', 0)
        this.TabButton('录屏', 1)
      }
      .width('100%')

      if (this.tab === 0) {
        Column({ space: 12 }) {
          Text('内容级高清截图')
            .fontSize(16)
            .fontColor('#EAF1FB')
          Row({ space: 8 }) {
            Button('1x')
              .layoutWeight(1)
              .backgroundColor(this.screenshotScale === 1 ? '#3D7BFF' : '#151D29')
              .onClick(() => {
                this.screenshotScale = 1;
              })
            Button('2x')
              .layoutWeight(1)
              .backgroundColor(this.screenshotScale === 2 ? '#3D7BFF' : '#151D29')
              .onClick(() => {
                this.screenshotScale = 2;
              })
          }
          .width('100%')
          Row({ space: 8 }) {
            Button('PNG')
              .layoutWeight(1)
              .backgroundColor(this.imageFormat === ImageFormat.PNG ? '#3D7BFF' : '#151D29')
              .onClick(() => {
                this.imageFormat = ImageFormat.PNG;
              })
            Button('JPEG')
              .layoutWeight(1)
              .backgroundColor(this.imageFormat === ImageFormat.JPEG ? '#3D7BFF' : '#151D29')
              .onClick(() => {
                this.imageFormat = ImageFormat.JPEG;
              })
          }
          .width('100%')
          Text('JPEG 质量 ' + this.quality)
            .fontSize(12)
            .fontColor('#9FB2CC')
          Slider({ value: this.quality, min: 50, max: 100, step: 1 })
            .width('100%')
            .selectedColor('#3D7BFF')
            .onChange((v: number) => {
              this.quality = Math.floor(v);
            })
          Button('截屏')
            .width('100%')
            .height(44)
            .backgroundColor('#3D7BFF')
            .onClick(() => {
              this.takeScreenshot();
            })
          Button('网页 2x 截图（实验）')
            .width('100%')
            .height(40)
            .backgroundColor('#243247')
            .onClick(() => {
              router.pushUrl({ url: 'pages/WebShot' });
            })
          Button('悬浮球（实验）')
            .width('100%')
            .height(40)
            .backgroundColor('#243247')
            .onClick(() => {
              this.showFloat();
            })
          Text('输出：' + (1080 * this.screenshotScale) + 'x' +
            (2408 * this.screenshotScale))
            .fontSize(11)
            .fontColor('#6E8098')
        }
        .width('100%')
        .padding(16)
        .backgroundColor('#111720')
        .borderRadius(12)
      } else {
        Column({ space: 12 }) {
          Text('本地录屏')
            .fontSize(16)
            .fontColor('#EAF1FB')
          Row({ space: 8 }) {
            ForEach(['540p', '360p', '180p'], (p: string) => {
              Button(p)
                .layoutWeight(1)
                .backgroundColor(this.recordProfile === p ? '#3D7BFF' : '#151D29')
                .onClick(() => {
                  this.recordProfile = p;
                })
            }, (p: string) => p)
          }
          .width('100%')
          Row({ space: 8 }) {
            Button('开始预览')
              .layoutWeight(1)
              .backgroundColor('#3D7BFF')
              .onClick(() => {
                this.startPreview();
              })
            Button('停止')
              .layoutWeight(1)
              .backgroundColor('#243247')
              .onClick(() => {
                this.stopPreview();
              })
          }
          .width('100%')
          Button('开始录制 MP4')
            .width('100%')
            .height(44)
            .backgroundColor('#243247')
            .onClick(() => {
              this.startRecord();
            })
          Text(this.stats)
            .fontSize(12)
            .fontColor('#9FB2CC')
        }
        .width('100%')
        .padding(16)
        .backgroundColor('#111720')
        .borderRadius(12)
      }

      Text(this.status)
        .fontSize(12)
        .fontColor('#9FB2CC')
        .width('100%')
    }
    .width('100%')
    .height('100%')
    .padding(16)
    .backgroundColor('#0B0F16')
  }
}
