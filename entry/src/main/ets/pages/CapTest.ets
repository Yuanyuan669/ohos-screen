import screencap from 'libscreencap.so'
import abilityAccessCtrl from '@ohos.abilityAccessCtrl'
import common from '@ohos.app.ability.common'

@Entry
@Component
struct CapTest {
  @State status: string = 'requesting permission'
  @State stats: string = ''
  @State profile: string = '540p'
  private timer: number = -1

  aboutToAppear(): void {
    const at = abilityAccessCtrl.createAtManager()
    const ctx = getContext(this) as common.UIAbilityContext
    at.requestPermissionsFromUser(ctx, ['ohos.permission.MICROPHONE']).then((res) => {
      this.status = 'permission result: ' + JSON.stringify(res.authResults)
      this.begin()
    }).catch((e: Error) => {
      this.status = 'permission error: ' + e.message
      this.begin()
    })
  }

  private begin(): void {
    const ctx = getContext(this) as common.UIAbilityContext
    const ret: number = screencap.start(ctx.filesDir, this.profile) as number
    this.status = ret === 0 ? `capture started (${this.profile})` : `start failed: ${ret}`
    if (this.timer < 0) {
      this.timer = setInterval(() => {
        this.stats = screencap.stats() as string
      }, 500)
    }
    this.stats = screencap.stats() as string
  }

  private switchProfile(profile: string): void {
    screencap.stop()
    this.profile = profile
    this.begin()
  }

  aboutToDisappear(): void {
    if (this.timer >= 0) {
      clearInterval(this.timer)
      this.timer = -1
    }
    screencap.stop()
  }

  build() {
    Column({ space: 10 }) {
      Text('AVScreenCapture PoC')
        .fontSize(24)
        .fontWeight(FontWeight.Bold)
      LoadingProgress()
        .width(64)
        .height(64)
      Text(this.status)
        .fontSize(16)
      Row({ space: 8 }) {
        Button('540p')
          .onClick(() => this.switchProfile('540p'))
        Button('180p')
          .onClick(() => this.switchProfile('180p'))
        Button('360p')
          .onClick(() => this.switchProfile('360p'))
      }
      Text(this.stats)
        .fontSize(14)
        .width('100%')
      Button('Stop')
        .onClick(() => {
          screencap.stop()
          this.status = 'stopped'
        })
    }
    .width('100%')
    .height('100%')
    .padding(20)
    .alignItems(HorizontalAlign.Start)
  }
}
