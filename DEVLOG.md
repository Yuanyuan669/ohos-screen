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
