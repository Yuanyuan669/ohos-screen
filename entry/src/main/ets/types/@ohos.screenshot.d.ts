declare module '@ohos.screenshot' {
  import image from '@ohos.multimedia.image';

  interface ScreenshotOptions {
    displayId?: number;
  }

  namespace screenshot {
    function save(options?: ScreenshotOptions): Promise<image.PixelMap>;
  }

  export default screenshot;
}
