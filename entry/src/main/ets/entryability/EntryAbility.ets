import { AbilityConstant, ConfigurationConstant, UIAbility, Want, Configuration } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { window } from '@kit.ArkUI';
import { wantAgent, WantAgent } from '@kit.AbilityKit';
import { backgroundTaskManager } from '@kit.BackgroundTasksKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { AppContextHolder } from '../common/AppContextHolder';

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
    AppStorage.setOrCreate('systemDarkFlag',
      this.context.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
  }

  onConfigurationUpdate(newConfig: Configuration): void {
    AppStorage.setOrCreate('systemDarkFlag',
      newConfig.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
  }

  onDestroy(): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onDestroy');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    // Main window is created, set main page for this ability
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageCreate');

    try {
      let mainWindow = windowStage.getMainWindowSync();
      mainWindow.setWindowLayoutFullScreen(true).then(() => {
        syncAvoidArea(mainWindow);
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
    } catch (err) {
      hilog.error(DOMAIN, 'testTag', 'Failed to prepare immersive window. Cause: %{public}s', JSON.stringify(err));
    }

    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, 'testTag', 'Failed to load the content. Cause: %{public}s', JSON.stringify(err));
        return;
      }
      hilog.info(DOMAIN, 'testTag', 'Succeeded in loading the content.');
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
  }

  onBackground(): void {
    // Ability has back to background; the VPN extension keeps the tunnel alive.
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onBackground');
    this.startVpnKeepAliveTask();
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
      // 心跳由 VPN 扩展每 10 秒写入；超过 60 秒未更新视为 VPN 已停止
      return (Date.now() / 1000 - fs.statSync(path).mtime) < 60;
    } catch (err) {
      return false;
    }
  }

  private startVpnKeepAliveTask(): void {
    // VPN 连接期间属于持续数据传输场景：按官方 FAQ 方案，退后台时申请
    // DATA_TRANSFER 长时任务，防止主进程与 VPN 扩展进程被系统冻结导致
    // VPN 断开（issue #15）
    if (!this.vpnRunning()) {
      return;
    }
    let ctx = this.context;
    let wantAgentInfo: wantAgent.WantAgentInfo = {
      wants: [{
        bundleName: 'com.xii.v2rayh',
        abilityName: 'EntryAbility'
      }],
      operationType: wantAgent.OperationType.START_ABILITY,
      requestCode: 0
    };
    wantAgent.getWantAgent(wantAgentInfo).then((agent: WantAgent) => {
      backgroundTaskManager.startBackgroundRunning(ctx,
        backgroundTaskManager.BackgroundMode.DATA_TRANSFER, agent).then(() => {
        hilog.info(DOMAIN, 'testTag', 'vpn keep-alive task started on background');
      }).catch((err: BusinessError) => {
        // 已有长时任务在运行时忽略（如"后台保活"开关已开启）
        hilog.warn(DOMAIN, 'testTag', 'vpn keep-alive task not started: %{public}s', JSON.stringify(err));
      });
    }).catch((err: BusinessError) => {
      hilog.error(DOMAIN, 'testTag', 'getWantAgent failed: %{public}s', JSON.stringify(err));
    });
  }
}