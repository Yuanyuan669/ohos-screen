/// <reference path="../types/@ohos.screenshot.d.ts" />
import window from '@ohos.window';
import promptAction from '@ohos.promptAction';
import common from '@ohos.app.ability.common';
import ScreenshotManager from '@ohos.screenshot';
import image from '@ohos.multimedia.image';
import fs from '@ohos.file.fs';
import screencap from 'libscreencap.so';
import { saveBytesToGallery, saveFileToGallery } from '../services/GallerySaver';

@Entry
@Component
struct FloatBall {
  @State posX: number = 790;
  @State posY: number = 1200;
  @State ballVisible: boolean = true;
  @State recording: boolean = false;
  @State recordPath: string = '';
  private startX: number = 0;
  private startY: number = 0;
  private touchX: number = 0;
  private touchY: number = 0;
  private touchStart: number = 0;
  private moved: boolean = false;
  private floatWindow: window.Window | null = null;

  aboutToAppear(): void {
    const ctx = getContext(this) as common.UIAbilityContext;
    window.getLastWindow(ctx).then((win: window.Window) => {
      this.floatWindow = win;
      win.moveWindowTo(this.posX, this.posY);
    });
  }

  private close(): void {
    if (this.floatWindow !== null) {
      this.floatWindow.destroyWindow();
      this.floatWindow = null;
    }
  }

  private async capture(): Promise<void> {
    try {
      this.ballVisible = false;
      await new Promise<void>((resolve) => setTimeout(() => resolve(), 300));
      const pixel = await ScreenshotManager.save();
      const packer = image.createImagePacker();
      const data = await packer.packing(pixel, { format: 'image/png', quality: 100 });
      const ctx = getContext(this) as common.UIAbilityContext;
      const name = 'OhScreen_' + Date.now() + '.png';
      const path = ctx.filesDir + '/' + name;
      const file = fs.openSync(path,
        fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
      fs.writeSync(file.fd, data);
      fs.closeSync(file);
      await saveBytesToGallery(ctx, data, name);
      promptAction.showToast({ message: '截图已保存到图库' });
    } catch (e) {
      const err = e as Error;
      console.error('capture failed: ' + JSON.stringify(e));
      promptAction.showToast({ message: '截图失败: ' + err.message });
    } finally {
      this.ballVisible = true;
    }
  }

  private async toggleRecord(): Promise<void> {
    const ctx = getContext(this) as common.UIAbilityContext;
    if (!this.recording) {
      const path = ctx.filesDir + '/rec_' + Date.now() + '.mp4';
      const ret = screencap.recordStart(path, 1080, 2408, 6000000, 30) as number;
      if (ret === 0) {
        this.recordPath = path;
        this.recording = true;
        promptAction.showToast({ message: '开始录屏' });
      } else {
        promptAction.showToast({ message: '录屏启动失败: ' + ret });
      }
      return;
    }
    const ret = screencap.recordStop() as number;
    this.recording = false;
    if (ret !== 0) {
      promptAction.showToast({ message: '录屏停止异常: ' + ret });
      return;
    }
    await new Promise<void>((resolve) => setTimeout(() => resolve(), 600));
    try {
      const name = 'OhScreen_' + Date.now() + '.mp4';
      await saveFileToGallery(ctx, this.recordPath, name);
      promptAction.showToast({ message: '录屏已保存到图库' });
    } catch (e) {
      const err = e as Error;
      console.error('record save failed: ' + JSON.stringify(e));
      promptAction.showToast({ message: '录屏保存失败: ' + err.message });
    }
  }

  build() {
    Row({ space: 8 }) {
      Button('截', { type: ButtonType.Circle })
        .width(40)
        .height(40)
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor('#FFFFFF')
        .backgroundColor('#E86A3A')
      Button(this.recording ? '停' : '录', { type: ButtonType.Circle })
        .width(40)
        .height(40)
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor('#FFFFFF')
        .backgroundColor(this.recording ? '#C63B3B' : '#3D7BFF')
    }
    .width(88)
    .height(40)
    .opacity(this.ballVisible ? 1 : 0)
    .backgroundColor('#00000000')
    .hitTestBehavior(HitTestMode.Block)
    .onTouch((event: TouchEvent) => {
      let touch: TouchObject | null = null;
      if (event.touches.length > 0) {
        touch = event.touches[0];
      } else if (event.changedTouches.length > 0) {
        touch = event.changedTouches[0];
      }
      if (touch === null) {
        return;
      }
      if (event.type === TouchType.Down) {
        this.startX = this.posX;
        this.startY = this.posY;
        this.touchX = touch.screenX;
        this.touchY = touch.screenY;
        this.touchStart = Date.now();
        this.moved = false;
      } else if (event.type === TouchType.Move) {
        const dx = touch.screenX - this.touchX;
        const dy = touch.screenY - this.touchY;
        if (Math.abs(dx) > 8 || Math.abs(dy) > 8) {
          this.moved = true;
        }
        if (this.moved) {
          this.posX = this.startX + dx;
          this.posY = this.startY + dy;
          if (this.floatWindow !== null) {
            this.floatWindow.moveWindowTo(this.posX, this.posY);
          }
        }
      } else if (event.type === TouchType.Up) {
        if (!this.moved) {
          if (Date.now() - this.touchStart > 800) {
            if (!this.recording) {
              this.close();
            }
          } else if (touch.x < 44) {
            this.capture();
          } else {
            this.toggleRecord();
          }
        }
      }
    })
  }
}
