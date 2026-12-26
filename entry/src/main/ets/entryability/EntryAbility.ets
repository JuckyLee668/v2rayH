import { AbilityConstant, ConfigurationConstant, UIAbility, Want, Configuration } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { window } from '@kit.ArkUI';
import { fileIo as fs } from '@kit.CoreFileKit';
import { AppContextHolder } from '../common/AppContextHolder';
import { VpnKeepAlive } from '../common/VpnKeepAlive';
import { PcTray } from '../common/PcTray';

const DOMAIN = 0x0000;

function syncAvoidArea(win: window.Window): void {
  try {
    let systemArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
    AppStorage.setOrCreate('topRectHeight', systemArea.topRect.height);
    let navArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
    AppStorage.setOrCreate('bottomRectHeight', navArea.bottomRect.height);
  } catch (err) {
    hilog.error(DOMAIN, 'testTag', 'Failed to get avoid area. Cause: %{public}s', JSON.stringify(err));
  }
}

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onCreate');
    AppContextHolder.set(this.context);
    VpnKeepAlive.attach(this.context);
    AppStorage.setOrCreate('systemDarkFlag',
      this.context.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
  }

  onConfigurationUpdate(newConfig: Configuration): void {
    AppStorage.setOrCreate('systemDarkFlag',
      newConfig.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
  }

  onDestroy(): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onDestroy');
    if (PcTray.isPc()) {
      PcTray.removeTray();
    }
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    // Main window is created, set main page for this ability
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageCreate');

    let mainWindow: window.Window | undefined = undefined;
    try {
      mainWindow = windowStage.getMainWindowSync();
      mainWindow.setWindowLayoutFullScreen(true).then(() => {
        syncAvoidArea(mainWindow as window.Window);
      }).catch((err: BusinessError) => {
        hilog.error(DOMAIN, 'testTag', 'Failed to set full screen. Cause: %{public}s', JSON.stringify(err));
      });
      syncAvoidArea(mainWindow);
      mainWindow.on('avoidAreaChange', (data: window.AvoidAreaOptions) => {
        if (data.type === window.AvoidAreaType.TYPE_SYSTEM) {
          AppStorage.setOrCreate('topRectHeight', data.area.topRect.height);
        } else if (data.type === window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR) {
          AppStorage.setOrCreate('bottomRectHeight', data.area.bottomRect.height);
        }
      });
      if (PcTray.isPc()) {
        PcTray.attach(this.context, mainWindow);
        mainWindow.on('windowWillClose', (): Promise<boolean> => {
          return PcTray.requestClose();
        });
      }
    } catch (err) {
      hilog.error(DOMAIN, 'testTag', 'Failed to prepare immersive window. Cause: %{public}s', JSON.stringify(err));
    }

    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, 'testTag', 'Failed to load the content. Cause: %{public}s', JSON.stringify(err));
        return;
      }
      hilog.info(DOMAIN, 'testTag', 'Succeeded in loading the content.');
      if (PcTray.isPc()) {
        PcTray.ensureTray();
      }
    });

    try {
      this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
    } catch (err) {
      hilog.error(DOMAIN, 'testTag', 'Failed to set colorMode. Cause: %{public}s', JSON.stringify(err));
    }
  }

  onWindowStageDestroy(): void {
    // Main window is destroyed, release UI related resources
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageDestroy');
  }

  onForeground(): void {
    // Ability has brought to foreground
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onForeground');
    VpnKeepAlive.onForeground();
  }

  onBackground(): void {
    // VPN 连接期间退到后台必须由 UIAbility 申请长时任务，否则主进程被冻结后
    // 会连带停止 VPN 扩展；扩展进程自己申请长时任务会被系统拒绝（401）
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onBackground');
    if (VpnKeepAlive.isWanted() || this.vpnRunning()) {
      VpnKeepAlive.ensure();
    }
  }

  private vpnRunning(): boolean {
    let ctx = AppContextHolder.get();
    if (ctx === undefined) {
      return false;
    }
    try {
      let path = ctx.filesDir + '/heartbeat.txt';
      if (!fs.accessSync(path)) {
        return false;
      }
      // 心跳由 VPN 扩展每 5 秒写入；超过 60 秒未更新视为 VPN 已停止
      return (Date.now() / 1000 - fs.statSync(path).mtime) < 60;
    } catch (err) {
      return false;
    }
  }

}
