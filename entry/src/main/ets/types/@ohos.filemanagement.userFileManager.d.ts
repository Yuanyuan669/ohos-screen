declare module '@ohos.filemanagement.userFileManager' {
  import common from '@ohos.app.ability.common';

  interface FileAsset {
    uri: string;
    displayName: string;
    open(mode: string): Promise<number>;
    close(fd: number): Promise<void>;
  }

  interface UserFileManager {
    createPhotoAsset(displayName: string): Promise<FileAsset>;
  }

  namespace userFileManager {
    function getUserFileMgr(context: common.Context): UserFileManager;
  }

  export default userFileManager;
}
