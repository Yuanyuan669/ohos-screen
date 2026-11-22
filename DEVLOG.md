# OhScreen DEVLOG

> 截图 + 录屏工程；投屏/远控在 `D:\ohos-remote`。
> 路线：内容级高清截图 → 可选超分 → 虚拟屏扩展。

## 2026-11-21 工程初始化

- 从 `D:\ohos-screentest` 复制，包名改为 `com.local.screen`，应用名 `OhScreen`。
- 目录重构：
  - ETS 分 `model/`、`services/`、`pages/`；
  - native 分 `include/`、`src/`、`third_party/x264/`。
- 定义 `ScreenService` 与 `ScreenTypes`：截图/录屏参数、结果、统计。
- native `screen_capture.h` 固定 `CaptureConfig` / `CaptureStats` 契约，截图与 MP4 录制留 TODO。
- 现有 AVScreenCapture 预览 + x264 推流实现保留，录屏页可启动预览看统计。
- 下一步：接入内容级 2x 截图（WebView/html2canvas 或 CDP），输出 PNG。

## 2026-11-22 内容级 2x 截图 PoC

- 新增 `pages/WebShot.ets`：WebView 加载 `rawfile/shot_test.html`，原生按钮触发 `html2canvas`。
- 输出链路：`canvas.toDataURL('image/png')` → 去掉 `data:image/png;base64,` 前缀 → 256 KB 分片经 `registerJavaScriptProxy('ohshot')` 回传 → ArkTS Base64 解码合并 → `filesDir/shot_<ts>.png`。
- 实测：`2160x3938` RGBA PNG，597 KB；字体边缘为重新栅格化结果，非 1080 插值。
- 坑：首版未去 base64 前缀，文件头不是 `89 50 4E 47`，PIL 无法识别；已修复。
- 坑：UI 显示的 `/data/storage/el2/base/...` 是沙箱视角，hdc 实际拉取用 `/data/app/el2/100/base/com.local.screen/haps/entry/files/...`。
- 下一步：WebShot 支持输入 URL，注入本地 html2canvas；验证 B 站/网易云页面，视频帧需另走 CDP 或 native 合成。

## 2026-11-22 外部页面 2x 截图

- `WebShot` 增加 URL 输入与“加载”；默认 `https://m.bilibili.com/`。
- 截图时若页面没有 `html2canvas`，用 `runJavaScript` 注入 rawfile 内的 198 KB 库；按 CSS 宽度计算 scale，使输出宽度固定 2160。
- B 站移动首页实测：`2160x3684` RGBA PNG，5.5 MB；封面图与文字均进入输出，文字为重新栅格化。
- 局限：html2canvas 不能可靠抓 `<video>` 当前帧；输入框聚焦时软键盘会缩小 WebView 视口，截图高度变短。
- 下一步：视频详情页验证；视频帧改用 CDP `Page.captureScreenshot`（deviceScaleFactor=2）或 native 合成。

## 2026-11-22 悬浮球与状态栏试验

- `SYSTEM_FLOAT_WINDOW` + `window.createWindow(TYPE_FLOAT)` 在 system_core 下可用；必须在 `loadContent` 之后设置透明背景，`setWindowDecorVisible(false)` 会报 `1300004 Unauthorized`。
- 悬浮球 `pages/FloatBall.ets`：40vp 圆钮，拖动 `moveWindowTo`，长按销毁窗口。点按先 `opacity(0)` 隐藏自身，再 `ScreenshotManager.save()`，用 `image.createImagePacker` 编 PNG，写入 `filesDir/system_<ts>.png`，最后恢复显示。实测主页悬浮球常驻，截图 `1080x2408` 且不含悬浮球。
- `@ohos.screenshot` 是 system API，公开 SDK 没有 d.ts；仓库内 `ets/types/@ohos.screenshot.d.ts` + 三斜线引用即可编译，运行时从系统模块加载。
- 状态栏下拉：尝试照抄 `com.ohos.screenshot` 的 `com.ohos.systemui.action.TOGGLE` 插件（extensionAbility + metadata），本机 SystemUI 未显示该开关；OH 4.1 没有第三方快捷开关公开 API，需改 SystemUI/系统服务。
- 当前悬浮球随应用进程存活；进程被杀/重启后消失。下一步用 service extension / 开机自启做常驻，或做通知常驻入口。


## 2026-11-22 悬浮球截图/录屏写入图库

- 截图与录屏统一通过 `services/GallerySaver.ets` 写入图库；OH 4.1 的 `photoAccessHelper.createAsset` 写视频会报 `14000011`，改用系统模块 `userFileManager.createPhotoAsset` + `FileAsset.open('w')`，图片和 MP4 均验证成功。
- 首次使用需允许“访问图片和视频”（`WRITE_IMAGEVIDEO`）；ACL 已在 `signing/homekiosk-profile.json` 和 `scripts/make-signing-material.sh` 中保留。
- 悬浮球两个按钮：截（系统截图 1080x2408）、录/停（AVScreenCapture 原始帧 + x264 + OH_AVMuxer 直接封装 MP4）。拖动移动窗口，长按 0.8s 关闭。
- 录屏按墙钟时间写 PTS，停止时补最后一帧，修复了静止画面只有 0.3s 的问题；实测 28.6s MP4 可被图库接收。
- 内容级 2x 仍只在 `WebShot` 的 WebView 内可行：全局悬浮球只能拿系统 framebuffer，无法访问其他应用的渲染树。WebShot 的 2160 宽 PNG 现已同时写入图库。
