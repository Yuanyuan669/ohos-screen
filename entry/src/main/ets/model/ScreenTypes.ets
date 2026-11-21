export enum ScreenMode {
  PREVIEW = 0,
  SCREENSHOT = 1,
  RECORD = 2,
  STREAM = 3
}

export enum ImageFormat {
  PNG = 0,
  JPEG = 1,
  WEBP = 2
}

export class ScreenshotOptions {
  width: number = 1080;
  height: number = 2408;
  scale: number = 1;
  format: ImageFormat = ImageFormat.PNG;
  quality: number = 95;
  saveToMediaLibrary: boolean = true;
}

export class RecordOptions {
  width: number = 1080;
  height: number = 2408;
  fps: number = 30;
  bitrate: number = 4000000;
  profile: string = '540p';
  audio: boolean = false;
}

export class CaptureStats {
  frames: number = 0;
  bytes: number = 0;
  fps: number = 0;
  width: number = 0;
  height: number = 0;
}

export class CaptureResult {
  success: boolean = false;
  path: string = '';
  message: string = '';
}
