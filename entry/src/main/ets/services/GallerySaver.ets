/// <reference path="../types/@ohos.filemanagement.userFileManager.d.ts" />
import fs from '@ohos.file.fs';
import common from '@ohos.app.ability.common';
import abilityAccessCtrl from '@ohos.abilityAccessCtrl';
import userFileManager from '@ohos.filemanagement.userFileManager';

let permissionReady = false;

async function ensureGalleryPermission(context: common.UIAbilityContext): Promise<void> {
  if (permissionReady) {
    return;
  }
  const atManager = abilityAccessCtrl.createAtManager();
  const result = await atManager.requestPermissionsFromUser(context,
    ['ohos.permission.WRITE_IMAGEVIDEO']);
  if (result.authResults.length > 0 && result.authResults[0] !== 0) {
    throw new Error('图库写入权限未授予');
  }
  permissionReady = true;
}

export async function saveBytesToGallery(context: common.UIAbilityContext, data: ArrayBuffer,
  name: string): Promise<string> {
  await ensureGalleryPermission(context);
  const manager = userFileManager.getUserFileMgr(context);
  const asset = await manager.createPhotoAsset(name);
  const fd = await asset.open('w');
  fs.writeSync(fd, data);
  fs.fsyncSync(fd);
  await asset.close(fd);
  return asset.uri;
}

export async function saveFileToGallery(context: common.UIAbilityContext,
  path: string, name: string): Promise<string> {
  const src = fs.openSync(path, fs.OpenMode.READ_ONLY);
  const stat = fs.statSync(path);
  const data = new ArrayBuffer(stat.size);
  fs.readSync(src.fd, data);
  fs.closeSync(src);
  return saveBytesToGallery(context, data, name);
}
