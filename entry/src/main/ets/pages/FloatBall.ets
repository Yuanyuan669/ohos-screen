/// <reference path="../types/@ohos.screenshot.d.ts" />
import window from '@ohos.window';
import promptAction from '@ohos.promptAction';
import common from '@ohos.app.ability.common';
import ScreenshotManager from '@ohos.screenshot';
import image from '@ohos.multimedia.image';
import fs from '@ohos.file.fs';

@Entry
@Component
struct FloatBall {
  @State posX: number = 900;
  @State posY: number = 1200;
  @State ballVisible: boolean = true;
  private startX: number = 0;
  private startY: number = 0;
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
      const path = ctx.filesDir + '/system_' + Date.now() + '.png';
      const file = fs.openSync(path,
        fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
      fs.writeSync(file.fd, data);
      fs.closeSync(file);
      promptAction.showToast({ message: '已截图' });
    } catch (e) {
      const err = e as Error;
      promptAction.showToast({ message: '截图失败: ' + err.message });
    } finally {
      this.ballVisible = true;
    }
  }

  build() {
    Column() {
      Stack() {
        Circle()
          .width(40)
          .height(40)
          .fill('#E86A3A')
        Text('截')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
      }
      .width(40)
      .height(40)
      .onClick(() => {
        this.capture();
      })
      .gesture(
        GestureGroup(GestureMode.Parallel,
          PanGesture({ direction: PanDirection.All, distance: 2 })
            .onActionStart(() => {
              this.startX = this.posX;
              this.startY = this.posY;
            })
            .onActionUpdate((event: GestureEvent) => {
              this.posX = this.startX + event.offsetX;
              this.posY = this.startY + event.offsetY;
              if (this.floatWindow !== null) {
                this.floatWindow.moveWindowTo(this.posX, this.posY);
              }
            }),
          LongPressGesture({ repeat: false })
            .onAction(() => {
              this.close();
            })
        )
      )
    }
    .width(40)
    .height(40)
    .opacity(this.ballVisible ? 1 : 0)
    .backgroundColor('#00000000')
  }
}

