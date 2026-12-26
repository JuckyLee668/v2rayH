import { common } from '@kit.AbilityKit';
import { statusBarManager } from '@kit.DeskTopExtensionKit';
import { image } from '@kit.ImageKit';
import { window } from '@kit.ArkUI';
import { emitter } from '@kit.BasicServicesKit';
import { deviceInfo } from '@kit.BasicServicesKit';

const CLOSE_TO_TRAY_KEY: string = 'pcCloseToTray';
const CLOSE_REQUEST_KEY: string = 'pcCloseRequest';
const DOUBLE_CLICK_MS: number = 320;
const MENU_SHOW: string = 'show';
const MENU_EXIT: string = 'exit';

interface TrayEventData {
  iconClickType?: string;
  menuCode?: string;
}

export class PcTray {
  private static ctx: common.UIAbilityContext | undefined = undefined;
  private static mainWindow: window.Window | undefined = undefined;
  private static added: boolean = false;
  private static clickHandler: ((eventData: emitter.EventData) => void) | undefined = undefined;
  private static menuHandler: ((eventData: emitter.EventData) => void) | undefined = undefined;
  private static clickTimerId: number = -1;
  private static lastClickAt: number = 0;
  private static closeResolver: ((allowClose: boolean) => void) | undefined = undefined;

  static isPc(): boolean {
    try {
      return deviceInfo.deviceType === deviceInfo.DeviceTypes.TYPE_2IN1;
    } catch (e) {
      return false;
    }
  }

  static attach(ctx: common.UIAbilityContext, mainWindow: window.Window): void {
    PcTray.ctx = ctx;
    PcTray.mainWindow = mainWindow;
  }

  static isCloseToTrayEnabled(): boolean {
    return AppStorage.get<boolean>(CLOSE_TO_TRAY_KEY) === true;
  }

  static setCloseToTrayEnabled(v: boolean): void {
    AppStorage.setOrCreate(CLOSE_TO_TRAY_KEY, v);
  }

  static getCloseRequest(): boolean {
    return AppStorage.get<boolean>(CLOSE_REQUEST_KEY) === true;
  }

  static clearCloseRequest(): void {
    AppStorage.setOrCreate(CLOSE_REQUEST_KEY, false);
  }

  /**
   * 窗口关闭按钮拦截入口（由 EntryAbility 的 windowWillClose 调用）。
   * 返回 true 表示取消本次关闭（最小化到托盘或等待用户选择），false 表示放行关闭。
   */
  static requestClose(): Promise<boolean> {
    if (PcTray.isCloseToTrayEnabled()) {
      PcTray.minimizeToTray();
      return Promise.resolve(true);
    }
    if (PcTray.closeResolver !== undefined) {
      return Promise.resolve(true);
    }
    AppStorage.setOrCreate(CLOSE_REQUEST_KEY, true);
    return new Promise<boolean>((resolve: (allowClose: boolean) => void): void => {
      PcTray.closeResolver = resolve;
    });
  }

  /** 关闭选择弹窗的用户结果：true=关闭应用，false=最小化到托盘。 */
  static resolveCloseChoice(closeApp: boolean, remember: boolean): void {
    PcTray.clearCloseRequest();
    if (remember) {
      PcTray.setCloseToTrayEnabled(!closeApp);
    }
    let resolver: ((allowClose: boolean) => void) | undefined = PcTray.closeResolver;
    PcTray.closeResolver = undefined;
    if (closeApp) {
      if (resolver !== undefined) {
        resolver(false);
      }
    } else {
      PcTray.minimizeToTray();
      if (resolver !== undefined) {
        resolver(true);
      }
    }
  }

  static cancelCloseChoice(): void {
    PcTray.clearCloseRequest();
    let resolver: ((allowClose: boolean) => void) | undefined = PcTray.closeResolver;
    PcTray.closeResolver = undefined;
    if (resolver !== undefined) {
      resolver(true);
    }
  }

  static minimizeToTray(): void {
    let win: window.Window | undefined = PcTray.mainWindow;
    if (win === undefined) {
      return;
    }
    win.minimize().catch((err: Error): void => {
      console.error('minimizeToTray failed: ' + JSON.stringify(err));
    });
  }

  private static traySupported(): boolean {
    try {
      return canIUse('SystemCapability.PCService.StatusBarManager');
    } catch (e) {
      return false;
    }
  }

  static restoreWindow(): void {
    let win: window.Window | undefined = PcTray.mainWindow;
    if (win === undefined) {
      return;
    }
    let target: window.Window = win;
    target.restore().then((): void => {
      target.showWindow().catch((err: Error): void => {
        console.error('showWindow after restore failed: ' + JSON.stringify(err));
      });
    }).catch((err: Error): void => {
      target.showWindow().catch((e: Error): void => {
        console.error('showWindow failed: ' + JSON.stringify(e));
      });
      console.error('restore failed: ' + JSON.stringify(err));
    });
  }

  /** 添加系统托盘图标、右键菜单与左键点击监听；重复调用安全。 */
  static async ensureTray(): Promise<void> {
    let ctx: common.UIAbilityContext | undefined = PcTray.ctx;
    if (ctx === undefined || PcTray.added || !PcTray.traySupported()) {
      return;
    }
    try {
      let white: image.PixelMap = await PcTray.loadIcon(ctx, 'tray_white.svg');
      let black: image.PixelMap = await PcTray.loadIcon(ctx, 'tray_black.svg');

      let icon: statusBarManager.StatusBarIcon = { white: white, black: black };

      let showAction: statusBarManager.StatusBarMenuAction = {
        abilityName: 'EntryAbility',
        notifyOnly: true,
        menuCode: MENU_SHOW
      };
      let exitAction: statusBarManager.StatusBarMenuAction = {
        abilityName: 'EntryAbility',
        notifyOnly: true,
        menuCode: MENU_EXIT
      };
      let showSub: statusBarManager.StatusBarSubMenuItem = {
        subTitle: '显示主界面',
        menuAction: showAction,
        menuCode: MENU_SHOW
      };
      let exitSub: statusBarManager.StatusBarSubMenuItem = {
        subTitle: '退出 v2rayH',
        menuAction: exitAction,
        menuCode: MENU_EXIT
      };
      let rootItem: statusBarManager.StatusBarMenuItem = {
        title: 'v2rayH',
        subMenu: [showSub, exitSub]
      };
      let group: statusBarManager.StatusBarGroupMenu = [rootItem];

      let operation: statusBarManager.QuickOperation = {
        title: 'v2rayH',
        height: 1,
        abilityName: ''
      };

      let item: statusBarManager.StatusBarItem = {
        icons: icon,
        quickOperation: operation,
        statusBarGroupMenu: [group],
        hoverTips: 'v2rayH'
      };

      let supported: boolean = await statusBarManager.isStatusBarCapabilitySupported(ctx);
      console.info('PcTray capability supported=' + supported.toString());
      if (!supported) {
        return;
      }

      statusBarManager.addToStatusBar(ctx, item, (err: Error): void => {
        if (err) {
          console.error('PcTray addToStatusBar callback error: ' + JSON.stringify(err));
          return;
        }
        console.info('PcTray addToStatusBar callback ok');
      });

      PcTray.clickHandler = (eventData: emitter.EventData): void => {
        PcTray.handleTrayClick(eventData);
      };
      PcTray.menuHandler = (eventData: emitter.EventData): void => {
        PcTray.handleMenuClick(eventData);
      };
      statusBarManager.on('statusBarIconClick', PcTray.clickHandler);
      statusBarManager.on('rightMenuClick', PcTray.menuHandler);

      PcTray.added = true;
      console.info('PcTray icon added to status bar');
    } catch (e) {
      console.error('ensureTray failed: ' + JSON.stringify(e));
    }
  }

  private static async loadIcon(ctx: common.UIAbilityContext, name: string): Promise<image.PixelMap> {
    let bytes: ArrayBuffer = new ArrayBuffer(0);
    try {
      let data: Uint8Array = ctx.resourceManager.getRawFileContentSync(name);
      bytes = data.buffer.slice(data.byteOffset, data.byteOffset + data.byteLength) as ArrayBuffer;
    } catch (e) {
      console.error('read tray icon failed: ' + name + ' ' + JSON.stringify(e));
    }
    let source: image.ImageSource = image.createImageSource(bytes);
    let pixelMap: image.PixelMap = await source.createPixelMap();
    await source.release();
    return pixelMap;
  }

  private static readEvent(eventData: emitter.EventData): TrayEventData {
    let result: TrayEventData = {};
    let data: Record<string, Object> | undefined = eventData.data;
    if (data !== undefined && data !== null) {
      let clickType: Object | undefined = data['iconClickType'];
      if (typeof clickType === 'string') {
        result.iconClickType = clickType;
      }
      let code: Object | undefined = data['menuCode'];
      if (typeof code === 'string') {
        result.menuCode = code;
      }
    }
    return result;
  }

  private static handleTrayClick(eventData: emitter.EventData): void {
    let info: TrayEventData = PcTray.readEvent(eventData);
    if (info.iconClickType !== undefined && info.iconClickType !== 'leftClick') {
      return;
    }
    let now: number = Date.now();
    if (now - PcTray.lastClickAt <= DOUBLE_CLICK_MS) {
      PcTray.lastClickAt = 0;
      if (PcTray.clickTimerId >= 0) {
        clearTimeout(PcTray.clickTimerId);
        PcTray.clickTimerId = -1;
      }
      PcTray.restoreWindow();
      return;
    }
    PcTray.lastClickAt = now;
    PcTray.clickTimerId = setTimeout((): void => {
      PcTray.clickTimerId = -1;
      PcTray.restoreWindow();
    }, DOUBLE_CLICK_MS);
  }

  private static handleMenuClick(eventData: emitter.EventData): void {
    let info: TrayEventData = PcTray.readEvent(eventData);
    if (info.menuCode === MENU_SHOW) {
      PcTray.restoreWindow();
    } else if (info.menuCode === MENU_EXIT) {
      PcTray.exitApp();
    }
  }

  /** 托盘菜单“退出”：移除图标并直接结束 Ability，避免再次弹关闭选择框。 */
  private static exitApp(): void {
    let ctx: common.UIAbilityContext | undefined = PcTray.ctx;
    if (ctx === undefined) {
      return;
    }
    PcTray.removeTray();
    ctx.terminateSelf().catch((e: Error): void => {
      console.error('terminateSelf failed: ' + JSON.stringify(e));
    });
  }

  static removeTray(): void {
    let ctx: common.UIAbilityContext | undefined = PcTray.ctx;
    if (ctx === undefined || !PcTray.traySupported()) {
      return;
    }
    try {
      if (PcTray.clickHandler !== undefined) {
        statusBarManager.off('statusBarIconClick', PcTray.clickHandler);
        PcTray.clickHandler = undefined;
      }
      if (PcTray.menuHandler !== undefined) {
        statusBarManager.off('rightMenuClick', PcTray.menuHandler);
        PcTray.menuHandler = undefined;
      }
      if (PcTray.added) {
        statusBarManager.removeFromStatusBar(ctx);
        PcTray.added = false;
      }
    } catch (e) {
      console.error('removeTray failed: ' + JSON.stringify(e));
    }
  }
}
