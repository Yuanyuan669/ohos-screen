import screencap from 'libscreencap.so';
import {
  CaptureResult,
  CaptureStats,
  ImageFormat,
  RecordOptions,
  ScreenshotOptions
} from '../model/ScreenTypes';

export interface ScreenService {
  startPreview(profile: string): CaptureResult;
  stop(): void;
  getStats(): CaptureStats;
  captureScreenshot(options: ScreenshotOptions): Promise<CaptureResult>;
  startRecord(options: RecordOptions): Promise<CaptureResult>;
  stopRecord(): Promise<CaptureResult>;
}

export class NativeScreenService implements ScreenService {
  private captureDir: string = '/data/local/tmp';

  constructor(filesDir: string) {
    if (filesDir.length > 0) {
      this.captureDir = filesDir;
    }
  }

  startPreview(profile: string): CaptureResult {
    const result = new CaptureResult();
    try {
      const ret = screencap.start(this.captureDir, profile) as number;
      result.success = ret === 0;
      result.message = ret === 0 ? '预览已启动' : '预览启动失败: ' + ret;
    } catch (e) {
      result.message = '预览启动异常';
    }
    return result;
  }

  stop(): void {
    try {
      screencap.stop();
    } catch (e) {
      console.error('screen stop failed');
    }
  }

  getStats(): CaptureStats {
    const stats = new CaptureStats();
    try {
      const raw = screencap.stats() as string;
      if (raw.length > 0) {
        const parsed = JSON.parse(raw) as CaptureStats;
        stats.frames = parsed.frames;
        stats.bytes = parsed.bytes;
        stats.fps = parsed.fps;
        stats.width = parsed.width;
        stats.height = parsed.height;
      }
    } catch (e) {
      console.error('stats parse failed');
    }
    return stats;
  }

  captureScreenshot(options: ScreenshotOptions): Promise<CaptureResult> {
    const result = new CaptureResult();
    result.success = false;
    result.message = '内容级截图尚未接入 native：计划 ' + options.scale + 'x/' +
      (options.format === ImageFormat.PNG ? 'PNG' : 'JPEG');
    return Promise.resolve(result);
  }

  startRecord(options: RecordOptions): Promise<CaptureResult> {
    const result = new CaptureResult();
    result.success = false;
    result.message = '本地 MP4 录制尚未接入 native：' + options.profile;
    return Promise.resolve(result);
  }

  stopRecord(): Promise<CaptureResult> {
    const result = new CaptureResult();
    result.success = false;
    result.message = '录制未启动';
    return Promise.resolve(result);
  }
}
