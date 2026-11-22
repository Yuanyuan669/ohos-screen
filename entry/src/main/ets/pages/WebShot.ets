import webview from '@ohos.web.webview';
import fs from '@ohos.file.fs';
import util from '@ohos.util';
import common from '@ohos.app.ability.common';
import { saveFileToGallery } from '../services/GallerySaver';

class ShotBridge {
  private parts: Array<Uint8Array> = [];
  private bytes: number = 0;
  private path: string;
  onFinished: (path: string, width: number, height: number) => void = () => {};
  onFailed: (message: string) => void = () => {};

  constructor(path: string) {
    this.path = path;
  }

  setPath(path: string): void {
    this.path = path;
  }

  onChunk(data: string): void {
    try {
      const part = new util.Base64Helper().decodeSync(data);
      this.parts.push(part);
      this.bytes += part.byteLength;
    } catch (e) {
      this.onFailed('解码截图数据失败');
    }
  }

  onDone(width: number, height: number, size: number): void {
    try {
      const merged = new Uint8Array(this.bytes);
      let offset = 0;
      for (let i = 0; i < this.parts.length; i++) {
        merged.set(this.parts[i], offset);
        offset += this.parts[i].byteLength;
      }
      const file = fs.openSync(this.path,
        fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
      fs.writeSync(file.fd, merged.buffer);
      fs.closeSync(file);
      this.parts = [];
      this.bytes = 0;
      this.onFinished(this.path, width, height);
    } catch (e) {
      this.onFailed('写入 PNG 失败');
    }
  }

  onError(message: string): void {
    this.parts = [];
    this.bytes = 0;
    this.onFailed(message);
  }
}

@Entry
@Component
struct WebShot {
  private controller: webview.WebviewController = new webview.WebviewController();
  private bridge: ShotBridge | null = null;
  private lib: string = '';
  private filesDir: string = '';
  @State status: string = '加载页面中';
  @State shotPath: string = '';
  @State shotSize: string = '';
  @State url: string = 'https://m.bilibili.com/';

  aboutToAppear(): void {
    const ctx = getContext(this) as common.UIAbilityContext;
    this.filesDir = ctx.filesDir;
    const path = ctx.filesDir + '/shot_' + Date.now() + '.png';
    const raw = ctx.resourceManager.getRawFileContentSync('html2canvas.min.js');
    this.lib = util.TextDecoder.create('utf-8').decodeWithStream(raw);
    this.bridge = new ShotBridge(path);
    this.bridge.onFinished = (p: string, w: number, h: number) => {
      this.shotPath = p;
      this.shotSize = w + 'x' + h;
      this.status = '完成：' + w + 'x' + h + '，正在写入图库';
      const ctx = getContext(this) as common.UIAbilityContext;
      const name = p.substring(p.lastIndexOf('/') + 1);
      saveFileToGallery(ctx, p, name).then(() => {
        this.status = '已保存到图库：' + w + 'x' + h;
      }).catch((e: Error) => {
        this.status = '已生成文件，图库写入失败：' + e.message;
      });
    };
    this.bridge.onFailed = (message: string) => {
      this.status = '失败：' + message;
    };
  }

  private capture(): void {
    if (this.bridge !== null) {
      this.bridge.setPath(this.filesDir + '/shot_' + Date.now() + '.png');
    }
    this.shotPath = '';
    this.status = '正在重绘…';
    this.controller.runJavaScript('document.activeElement && document.activeElement.blur()');
    const script = '(function(){' +
      'if(typeof html2canvas==="undefined"){' + this.lib + '}' +
      '(async function(){try{' +
      'var w=document.documentElement.clientWidth||window.innerWidth||360;' +
      'var h=window.innerHeight||2408;' +
      'var s=Math.max(1,2160/w);' +
      'var c=await html2canvas(document.body,{scale:s,backgroundColor:"#ffffff",' +
      'useCORS:true,logging:false,width:w,height:h,windowWidth:w,windowHeight:h});' +
      'var d=c.toDataURL("image/png");d=d.substring(d.indexOf(",")+1);' +
      'var size=262144,total=Math.ceil(d.length/size);' +
      'for(var i=0;i<total;i++){window.ohshot.onChunk(d.substring(i*size,(i+1)*size));}' +
      'window.ohshot.onDone(c.width,c.height,d.length);' +
      '}catch(e){window.ohshot.onError(String(e));}})();})()';
    try {
      this.controller.runJavaScript(script);
    } catch (e) {
      this.status = '执行截图脚本失败';
    }
  }

  private loadPage(): void {
    if (this.url.length === 0) {
      return;
    }
    this.status = '加载 ' + this.url;
    try {
      this.controller.loadUrl(this.url);
    } catch (e) {
      this.status = '加载失败';
    }
  }

  build() {
    Column({ space: 10 }) {
      Text('网页 2x 截图')
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor('#EAF1FB')
        .width('100%')
      Row({ space: 8 }) {
        TextInput({ text: this.url, placeholder: 'https://m.bilibili.com/' })
          .layoutWeight(1)
          .height(38)
          .fontSize(12)
          .fontColor('#EAF1FB')
          .backgroundColor('#141C28')
          .onChange((value: string) => {
            this.url = value;
          })
        Button('加载')
          .width(76)
          .height(38)
          .backgroundColor('#243247')
          .onClick(() => {
            this.loadPage();
          })
      }
      .width('100%')
      Row({ space: 8 }) {
        Button('2x 截图')
          .layoutWeight(1)
          .height(40)
          .backgroundColor('#3D7BFF')
          .onClick(() => {
            this.capture();
          })
        Button('返回')
          .width(90)
          .height(40)
          .backgroundColor('#243247')
          .onClick(() => {
            this.controller.backward();
          })
      }
      .width('100%')
      Text(this.status)
        .fontSize(12)
        .fontColor('#9FB2CC')
        .width('100%')
      if (this.shotPath.length > 0) {
        Text('输出 ' + this.shotSize + '\n' +
          this.shotPath.substring(this.shotPath.lastIndexOf('/') + 1))
          .fontSize(10)
          .fontColor('#6E8098')
          .width('100%')
          .maxLines(3)
      }
      Web({ src: $rawfile('shot_test.html'), controller: this.controller })
        .width('100%')
        .layoutWeight(1)
        .javaScriptAccess(true)
        .domStorageAccess(true)
        .fileAccess(true)
        .onControllerAttached(() => {
          try {
            if (this.bridge !== null) {
              this.controller.registerJavaScriptProxy(
                this.bridge, 'ohshot', ['onChunk', 'onDone', 'onError']);
            }
          } catch (e) {
            this.status = '注册 JS 桥失败';
          }
        })
        .onPageEnd(() => {
          this.status = '页面已加载，点 2x 截图';
        })
    }
    .width('100%')
    .height('100%')
    .padding(12)
    .backgroundColor('#0B0F16')
  }
}
