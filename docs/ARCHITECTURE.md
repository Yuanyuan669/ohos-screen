# OhScreen 工程结构

OhScreen 负责本机截图与录屏；投屏/远控仍归 `ohos-remote`，不混在一起。

## 目录

```
ohos-screen/
  AppScope/
  entry/
    src/main/
      ets/
        entryability/EntryAbility.ets
        common/Logger.ets
        model/ScreenTypes.ets       # 选项、结果、统计类型
        services/ScreenService.ets  # 服务接口 + native 适配
        pages/Index.ets             # 截图/录屏入口
        pages/CapTest.ets           # 旧 native PoC，保留调试
      cpp/
        CMakeLists.txt
        include/screen_capture.h    # native 采集契约
        src/screencap.cpp           # AVScreenCapture + x264 现有实现
        third_party/x264/
      resources/
      module.json5
  scripts/
  signing/                          # 不入库
  docs/ARCHITECTURE.md
```

## 分层

- `model/`：纯数据类型，不依赖 UI/native。
- `services/ScreenService.ets`：ArkTS 侧接口，UI 只依赖它。
- `cpp/include/screen_capture.h`：native 侧契约，截图/录屏/推流共用采集回调。
- `cpp/src/`：AVScreenCapture、编码、封装实现。

## 接口

```ts
interface ScreenService {
  startPreview(profile: string): CaptureResult;
  stop(): void;
  getStats(): CaptureStats;
  captureScreenshot(options: ScreenshotOptions): Promise<CaptureResult>;
  startRecord(options: RecordOptions): Promise<CaptureResult>;
  stopRecord(): Promise<CaptureResult>;
}
```

Native：

```cpp
int32_t StartPreview(const CaptureConfig&);
void StopCapture();
CaptureStats GetStats();
int32_t CaptureScreenshot(const CaptureConfig&);  // TODO
int32_t StartRecording(const CaptureConfig&);     // TODO
int32_t StopRecording();                          // TODO
```

## 里程碑

1. 工程结构 + 接口 + 现有预览链路可编译；
2. 内容级高清截图：2x / PNG；
3. 本地 MP4 录屏；
4. 可选超分后处理；
5. 虚拟屏高分辨率（独立扩展）。
