import { common, WantAgent, wantAgent } from '@kit.AbilityKit';
import { backgroundTaskManager } from '@kit.BackgroundTasksKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { notificationManager } from '@kit.NotificationKit';
import { statistics } from '@kit.NetworkKit';

/**
 * VPN 长时任务（后台保活）统一管理。
 *
 * 注意：Stage 模型下长时任务只能由 UIAbility 申请（VpnExtensionAbility 申请会返回 401），
 * 因此这里只持有 EntryAbility 的 UIAbilityContext。
 *
 * 参考 ClashMate 的保活方式：
 * 1. DATA_TRANSFER 长时任务需要持续刷新实况窗进度（这里每 2 秒带上 TUN 实时流量），
 *    进度长期不变会被系统判定为空闲并暂停（reason=-1）；
 * 2. 任务丢失/被系统取消后由 5 秒一次的 reconcile 兜底补挂；
 * 3. dataTransfer 被系统按「低速率」暂停时，先 update 一次任务，仍无法恢复则停掉并重新申请，
 *    同时缩短补挂退避时间，尽量避免主进程被冻结后长时间无法自愈；
 * 4. 通知被用户移除时尊重用户选择，本次会话不再自动申请。
 */
const LIVE_VIEW_TYPE_CODE: number = 8;
const LIVE_VIEW_TEMPLATE: string = 'downloadTemplate';
const TUN_NAME: string = 'vpn-tun';
const PROGRESS_FIRST_DELAY_MS: number = 1000;
const PROGRESS_INTERVAL_MS: number = 2000;
const RECONCILE_INTERVAL_MS: number = 5000;
const REARM_DELAYS_MS: number[] = [5000, 15000, 30000, 60000];
const TASK_REFRESH_INTERVAL_MS: number = 30000;
const SUSPEND_RESCUE_DELAY_MS: number = 3000;
const SUSPEND_RESCUE_MAX: number = 3;
const LOG_THROTTLE_MS: number = 10 * 60 * 1000;

class TaskStartResult {
  ok: boolean = false;
  kind: string = '';
  notificationId: number = -1;
  continuousTaskId: number = -1;
  slotType: notificationManager.SlotType = notificationManager.SlotType.LIVE_VIEW;
}

export class VpnKeepAlive {
  private static ctx: common.UIAbilityContext | undefined = undefined;
  private static logger: ((line: string) => void) | undefined = undefined;
  // 当前连接希望保持后台运行
  private static wanted: boolean = false;
  // 已进入过后台保活流程（或用户显式开启），回前台时才会自动补挂长时任务
  private static engaged: boolean = false;
  // 用户主动删除保活通知后，本次连接不再自动申请
  private static userDismissed: boolean = false;
  private static active: boolean = false;
  private static starting: boolean = false;
  private static suspended: boolean = false;
  private static taskKind: string = '';
  private static notificationId: number = -1;
  private static continuousTaskId: number = -1;
  private static slotType: notificationManager.SlotType = notificationManager.SlotType.LIVE_VIEW;
  private static publishingProgress: boolean = false;
  private static progressFirstTimerId: number = -1;
  private static progressTimerId: number = -1;
  private static refreshTimerId: number = -1;
  private static suspendRescueTimerId: number = -1;
  private static suspendRescueAttempt: number = 0;
  private static reapplying: boolean = false;
  private static lastReapplyAt: number = 0;
  private static rearmTimerId: number = -1;
  private static reconcileTimerId: number = -1;
  private static rearmAttempt: number = 0;
  private static listenersRegistered: boolean = false;
  private static permissionChecked: boolean = false;
  private static trafficBaseRx: number = -1;
  private static trafficBaseTx: number = -1;
  private static trafficRx: number = 0;
  private static trafficTx: number = 0;
  // dataTransfer 因低速率/无进度被系统取消后，优先尝试 taskKeeping（避免再次被限流）
  private static preferTaskKeeping: boolean = false;
  private static nodeName: string = '';
  private static sessionStartedAt: number = 0;
  private static lastLogAt: number = 0;

  static attach(ctx: common.UIAbilityContext): void {
    VpnKeepAlive.ctx = ctx;
    VpnKeepAlive.registerListeners();
    VpnKeepAlive.startReconcile();
  }

  static setLogger(logger: (line: string) => void): void {
    VpnKeepAlive.logger = logger;
  }

  /** 连接时在前台提前申请通知授权，保证后台实况窗进度能持续刷新。 */
  static requestNotificationPermission(): void {
    let ctx = VpnKeepAlive.ctx;
    if (ctx === undefined) {
      return;
    }
    VpnKeepAlive.ensureNotificationPermission(ctx);
  }

  /** 新的 VPN 连接会话开始：重置用户删除通知的抑制状态，并记录用于通知展示的信息。 */
  static beginSession(nodeName: string, startedAt: number): void {
    VpnKeepAlive.wanted = true;
    VpnKeepAlive.userDismissed = false;
    VpnKeepAlive.rearmAttempt = 0;
    VpnKeepAlive.suspendRescueAttempt = 0;
    VpnKeepAlive.lastReapplyAt = 0;
    VpnKeepAlive.nodeName = nodeName;
    VpnKeepAlive.sessionStartedAt = startedAt > 0 ? startedAt : Date.now();
  }

  static isWanted(): boolean {
    return VpnKeepAlive.wanted && !VpnKeepAlive.userDismissed;
  }

  /** 申请（或补挂）长时任务。 */
  static async ensure(): Promise<void> {
    if (VpnKeepAlive.userDismissed) {
      return;
    }
    VpnKeepAlive.wanted = true;
    VpnKeepAlive.engaged = true;
    if (VpnKeepAlive.ctx === undefined) {
      return;
    }
    VpnKeepAlive.registerListeners();
    if (VpnKeepAlive.starting) {
      return;
    }
    // 暂停态的长时任务无法直接再申请（9800005），先停掉再重新挂一个
    if (VpnKeepAlive.suspended) {
      VpnKeepAlive.reapplySuspendedTask(false);
      return;
    }
    if (VpnKeepAlive.active) {
      return;
    }
    VpnKeepAlive.clearRearmTimer();
    await VpnKeepAlive.startTask();
  }

  /** 应用回到前台：如果之前处于后台保活流程但任务已丢失，立即补挂。 */
  static onForeground(): void {
    if (!VpnKeepAlive.isWanted() || !VpnKeepAlive.engaged) {
      return;
    }
    if (VpnKeepAlive.starting) {
      return;
    }
    VpnKeepAlive.clearRearmTimer();
    if (VpnKeepAlive.suspended) {
      VpnKeepAlive.reapplySuspendedTask(true);
      return;
    }
    if (VpnKeepAlive.active) {
      return;
    }
    VpnKeepAlive.ensure();
  }

  /** 定时兜底：事件丢失或系统静默回收时也能恢复长时任务。 */
  static ensureIfNeeded(): void {
    if (!VpnKeepAlive.isWanted() || !VpnKeepAlive.engaged) {
      return;
    }
    if (VpnKeepAlive.starting) {
      return;
    }
    if (VpnKeepAlive.suspended) {
      VpnKeepAlive.reapplySuspendedTask(false);
      return;
    }
    if (VpnKeepAlive.active) {
      return;
    }
    if (VpnKeepAlive.rearmTimerId >= 0) {
      return;
    }
    VpnKeepAlive.ensure();
  }

  /** VPN 断开/切换失败时彻底释放长时任务。 */
  static async release(): Promise<void> {
    VpnKeepAlive.wanted = false;
    VpnKeepAlive.engaged = false;
    VpnKeepAlive.clearRearmTimer();
    VpnKeepAlive.rearmAttempt = 0;
    await VpnKeepAlive.stopTask();
  }

  private static startReconcile(): void {
    if (VpnKeepAlive.reconcileTimerId >= 0) {
      return;
    }
    VpnKeepAlive.reconcileTimerId = setInterval(() => {
      VpnKeepAlive.ensureIfNeeded();
    }, RECONCILE_INTERVAL_MS);
  }

  private static async stopTask(): Promise<void> {
    VpnKeepAlive.stopProgress();
    VpnKeepAlive.stopTaskRefresh();
    VpnKeepAlive.clearSuspendRescue();
    VpnKeepAlive.resetTrafficBase();
    let wasActive: boolean = VpnKeepAlive.active;
    let ctx = VpnKeepAlive.ctx;
    VpnKeepAlive.active = false;
    VpnKeepAlive.suspended = false;
    VpnKeepAlive.resetTaskIds();
    if (!wasActive || ctx === undefined) {
      return;
    }
    try {
      await backgroundTaskManager.stopBackgroundRunning(ctx);
      VpnKeepAlive.log('后台保活长时任务已停止');
    } catch (e) {
      VpnKeepAlive.log('停止长时任务失败: ' + JSON.stringify(e));
    }
  }

  /**
   * 系统把 dataTransfer 任务按「低速率」暂停后，应用进程会被冻结，实况窗刷新也跟着停；
   * 重新挂一个长时任务比等待系统恢复更快。这里先停掉暂停态任务再重新申请。
   */
  private static async reapplySuspendedTask(force: boolean): Promise<void> {
    if (!VpnKeepAlive.isWanted() || VpnKeepAlive.ctx === undefined) {
      return;
    }
    if (VpnKeepAlive.reapplying || VpnKeepAlive.starting) {
      return;
    }
    let now: number = Date.now();
    if (!force && now - VpnKeepAlive.lastReapplyAt < TASK_REFRESH_INTERVAL_MS) {
      return;
    }
    VpnKeepAlive.reapplying = true;
    VpnKeepAlive.lastReapplyAt = now;
    VpnKeepAlive.log('长时任务处于暂停态，重新申请保活任务');
    try {
      VpnKeepAlive.stopProgress();
      VpnKeepAlive.stopTaskRefresh();
      VpnKeepAlive.resetTrafficBase();
      let wasActive: boolean = VpnKeepAlive.active;
      let ctx = VpnKeepAlive.ctx;
      VpnKeepAlive.active = false;
      VpnKeepAlive.suspended = false;
      VpnKeepAlive.resetTaskIds();
      if (wasActive && ctx !== undefined) {
        try {
          await backgroundTaskManager.stopBackgroundRunning(ctx);
        } catch (e) {
          VpnKeepAlive.logThrottled('停止暂停态长时任务失败: ' + JSON.stringify(e));
        }
      }
      await VpnKeepAlive.startTask();
    } finally {
      VpnKeepAlive.reapplying = false;
    }
  }

  private static resetTaskIds(): void {
    VpnKeepAlive.taskKind = '';
    VpnKeepAlive.notificationId = -1;
    VpnKeepAlive.continuousTaskId = -1;
    VpnKeepAlive.slotType = notificationManager.SlotType.LIVE_VIEW;
    VpnKeepAlive.publishingProgress = false;
  }

  private static resetTrafficBase(): void {
    VpnKeepAlive.trafficBaseRx = -1;
    VpnKeepAlive.trafficBaseTx = -1;
    VpnKeepAlive.trafficRx = 0;
    VpnKeepAlive.trafficTx = 0;
  }

  private static async startTask(): Promise<void> {
    let ctx = VpnKeepAlive.ctx;
    if (ctx === undefined || VpnKeepAlive.starting || VpnKeepAlive.active) {
      return;
    }
    VpnKeepAlive.starting = true;
    try {
      await VpnKeepAlive.ensureNotificationPermission(ctx);
      let agent: WantAgent | undefined = await VpnKeepAlive.buildWantAgent();
      if (agent === undefined) {
        VpnKeepAlive.scheduleRearm();
        return;
      }
      let result: TaskStartResult = await VpnKeepAlive.tryStart(ctx, agent);
      if (!result.ok) {
        if (VpnKeepAlive.isWanted()) {
          VpnKeepAlive.scheduleRearm();
        }
        return;
      }
      // 申请过程中会话已结束/被用户取消：立刻释放，避免残留长时任务
      if (!VpnKeepAlive.isWanted()) {
        try {
          await backgroundTaskManager.stopBackgroundRunning(ctx);
        } catch (e) {
          VpnKeepAlive.log('清理过期长时任务失败: ' + JSON.stringify(e));
        }
        return;
      }
      VpnKeepAlive.active = true;
      VpnKeepAlive.suspended = false;
      VpnKeepAlive.taskKind = result.kind;
      VpnKeepAlive.notificationId = result.notificationId;
      VpnKeepAlive.continuousTaskId = result.continuousTaskId;
      VpnKeepAlive.slotType = result.slotType;
      VpnKeepAlive.rearmAttempt = 0;
      VpnKeepAlive.resetTrafficBase();
      if (VpnKeepAlive.sessionStartedAt <= 0) {
        VpnKeepAlive.sessionStartedAt = Date.now();
      }
      VpnKeepAlive.log('后台保活长时任务已开启(' + result.kind + ')');
      VpnKeepAlive.startProgress();
      VpnKeepAlive.startTaskRefresh();
    } catch (e) {
      VpnKeepAlive.log('开启长时任务异常: ' + JSON.stringify(e));
      VpnKeepAlive.scheduleRearm();
    } finally {
      VpnKeepAlive.starting = false;
    }
  }

  private static async ensureNotificationPermission(ctx: common.UIAbilityContext): Promise<void> {
    if (VpnKeepAlive.permissionChecked) {
      return;
    }
    VpnKeepAlive.permissionChecked = true;
    try {
      let enabled: boolean = await notificationManager.isNotificationEnabled();
      if (!enabled) {
        try {
          await notificationManager.requestEnableNotification(ctx);
        } catch (e) {
          VpnKeepAlive.log('请求通知授权失败: ' + JSON.stringify(e));
        }
        enabled = await notificationManager.isNotificationEnabled();
      }
      if (!enabled) {
        VpnKeepAlive.log('通知未授权，保活实况窗进度可能无法刷新');
      }
    } catch (e) {
      VpnKeepAlive.log('检查通知授权失败: ' + JSON.stringify(e));
    }
  }

  private static async buildWantAgent(): Promise<WantAgent | undefined> {
    try {
      let wantAgentInfo: wantAgent.WantAgentInfo = {
        wants: [{
          bundleName: 'com.xii.v2rayh',
          abilityName: 'EntryAbility'
        }],
        operationType: wantAgent.OperationType.START_ABILITY,
        requestCode: 0
      };
      return await wantAgent.getWantAgent(wantAgentInfo);
    } catch (e) {
      VpnKeepAlive.log('创建通知 WantAgent 失败: ' + JSON.stringify(e));
      return undefined;
    }
  }

  private static async tryStart(ctx: common.UIAbilityContext, agent: WantAgent): Promise<TaskStartResult> {
    if (VpnKeepAlive.preferTaskKeeping) {
      let keepingResult: TaskStartResult = await VpnKeepAlive.tryStartTaskKeeping(ctx, agent);
      if (keepingResult.ok) {
        VpnKeepAlive.preferTaskKeeping = false;
        return keepingResult;
      }
      keepingResult = await VpnKeepAlive.tryStartDataTransfer(ctx, agent);
      if (keepingResult.ok) {
        VpnKeepAlive.preferTaskKeeping = false;
      }
      return keepingResult;
    }
    let dataResult: TaskStartResult = await VpnKeepAlive.tryStartDataTransfer(ctx, agent);
    if (dataResult.ok) {
      return dataResult;
    }
    return await VpnKeepAlive.tryStartTaskKeeping(ctx, agent);
  }

  private static async tryStartDataTransfer(ctx: common.UIAbilityContext,
    agent: WantAgent): Promise<TaskStartResult> {
    let result = new TaskStartResult();
    try {
      // DATA_TRANSFER 没有匹配的实况窗子类型，不能走 ContinuousTaskRequest 的
      // backgroundTaskSubmodes（主类型与子类型必须匹配，否则校验失败会退回 taskKeeping）。
      // 使用文档推荐的 bgModes 重载，系统会自行创建可被同 ID 更新的通知。
      let modes: string[] = ['dataTransfer'];
      let res = await backgroundTaskManager.startBackgroundRunning(ctx, modes, agent);
      result.ok = true;
      result.kind = 'dataTransfer';
      if (res !== undefined && res !== null) {
        result.notificationId = res.notificationId;
        result.continuousTaskId = res.continuousTaskId !== undefined ? res.continuousTaskId : -1;
        result.slotType = res.slotType;
        VpnKeepAlive.log('dataTransfer 长时任务通知: id=' + res.notificationId.toString()
          + ', slotType=' + res.slotType.toString() + ', contentType=' + res.contentType.toString());
      }
      return result;
    } catch (e) {
      VpnKeepAlive.log('申请 dataTransfer 长时任务失败: ' + JSON.stringify(e));
      return result;
    }
  }

  private static async tryStartTaskKeeping(ctx: common.UIAbilityContext,
    agent: WantAgent): Promise<TaskStartResult> {
    let result = new TaskStartResult();
    try {
      let request = new backgroundTaskManager.ContinuousTaskRequest();
      request.backgroundTaskModes = [backgroundTaskManager.BackgroundTaskMode.MODE_TASK_KEEPING];
      request.backgroundTaskSubmodes = [backgroundTaskManager.BackgroundTaskSubmode.SUBMODE_NORMAL_NOTIFICATION];
      request.wantAgent = agent;
      let res = await backgroundTaskManager.startBackgroundRunning(ctx, request);
      result.ok = true;
      result.kind = 'taskKeeping';
      if (res !== undefined && res !== null) {
        result.notificationId = res.notificationId;
        result.continuousTaskId = res.continuousTaskId !== undefined ? res.continuousTaskId : -1;
      }
      return result;
    } catch (e) {
      VpnKeepAlive.log('申请 taskKeeping 长时任务失败: ' + JSON.stringify(e));
      return result;
    }
  }

  private static registerListeners(): void {
    if (VpnKeepAlive.listenersRegistered) {
      return;
    }
    VpnKeepAlive.listenersRegistered = true;
    try {
      backgroundTaskManager.on('continuousTaskCancel',
        (info: backgroundTaskManager.ContinuousTaskCancelInfo): void => {
          VpnKeepAlive.handleCancel(info);
        });
    } catch (e) {
      VpnKeepAlive.log('注册 continuousTaskCancel 监听失败: ' + JSON.stringify(e));
    }
    try {
      backgroundTaskManager.on('continuousTaskSuspend',
        (info: backgroundTaskManager.ContinuousTaskSuspendInfo): void => {
          VpnKeepAlive.handleSuspend(info);
        });
    } catch (e) {
      VpnKeepAlive.log('注册 continuousTaskSuspend 监听失败: ' + JSON.stringify(e));
    }
    try {
      backgroundTaskManager.on('continuousTaskActive',
        (info: backgroundTaskManager.ContinuousTaskActiveInfo): void => {
          VpnKeepAlive.handleActive(info);
        });
    } catch (e) {
      VpnKeepAlive.log('注册 continuousTaskActive 监听失败: ' + JSON.stringify(e));
    }
  }

  private static handleCancel(info: backgroundTaskManager.ContinuousTaskCancelInfo): void {
    if (!VpnKeepAlive.active) {
      return;
    }
    if (VpnKeepAlive.continuousTaskId >= 0 && info.id !== VpnKeepAlive.continuousTaskId) {
      return;
    }
    let oldKind: string = VpnKeepAlive.taskKind;
    let reason: number = info.reason;
    VpnKeepAlive.stopProgress();
    VpnKeepAlive.stopTaskRefresh();
    VpnKeepAlive.clearSuspendRescue();
    VpnKeepAlive.resetTrafficBase();
    VpnKeepAlive.active = false;
    VpnKeepAlive.suspended = false;
    VpnKeepAlive.resetTaskIds();
    if (reason === backgroundTaskManager.ContinuousTaskCancelReason.USER_CANCEL
      || reason === backgroundTaskManager.ContinuousTaskCancelReason.USER_CANCEL_REMOVE_NOTIFICATION) {
      // 用户主动移除通知，尊重用户选择，本次连接不再自动申请
      VpnKeepAlive.userDismissed = true;
      VpnKeepAlive.wanted = false;
      VpnKeepAlive.log('保活通知已被用户移除，本次连接不再自动申请长时任务');
      return;
    }
    if (oldKind === 'dataTransfer') {
      VpnKeepAlive.preferTaskKeeping = true;
    }
    VpnKeepAlive.log('长时任务被系统取消(reason=' + reason.toString() + ')，稍后自动重新申请');
    VpnKeepAlive.scheduleRearm();
  }

  private static handleSuspend(info: backgroundTaskManager.ContinuousTaskSuspendInfo): void {
    if (!VpnKeepAlive.active) {
      return;
    }
    if (VpnKeepAlive.continuousTaskId >= 0 && info.continuousTaskId !== VpnKeepAlive.continuousTaskId) {
      return;
    }
    if (info.suspendState === true) {
      VpnKeepAlive.suspended = true;
      // 暂停期间继续刷新实况窗，同时尽快换一个新的长时任务，避免主进程被冻结后无法自愈
      VpnKeepAlive.log('长时任务被系统暂停(reason=' + info.suspendReason.toString()
        + ' ' + VpnKeepAlive.suspendReasonText(info.suspendReason) + ')，准备重新申请');
      // 先尝试更新一次任务，部分低速率暂停可以通过 update 恢复
      VpnKeepAlive.refreshTask(true);
      VpnKeepAlive.scheduleSuspendRescue();
    } else {
      VpnKeepAlive.suspended = false;
      VpnKeepAlive.clearSuspendRescue();
      VpnKeepAlive.log('长时任务已恢复');
      if (VpnKeepAlive.taskKind === 'dataTransfer') {
        VpnKeepAlive.startProgress();
      }
    }
  }

  private static handleActive(info: backgroundTaskManager.ContinuousTaskActiveInfo): void {
    if (!VpnKeepAlive.active) {
      return;
    }
    if (VpnKeepAlive.continuousTaskId >= 0 && info.id !== VpnKeepAlive.continuousTaskId) {
      return;
    }
    if (VpnKeepAlive.suspended) {
      VpnKeepAlive.suspended = false;
      VpnKeepAlive.clearSuspendRescue();
      VpnKeepAlive.log('长时任务已恢复');
      if (VpnKeepAlive.taskKind === 'dataTransfer') {
        VpnKeepAlive.startProgress();
      }
    }
  }

  private static suspendReasonText(reason: number): string {
    if (reason === 4) {
      return '数据传输速率过低';
    }
    if (reason === 11) {
      return '违规使用长时任务';
    }
    if (reason === 12) {
      return '系统负载过高';
    }
    if (reason === 19) {
      return '用户未授权';
    }
    return 'reason=' + reason.toString();
  }

  private static clearRearmTimer(): void {
    if (VpnKeepAlive.rearmTimerId >= 0) {
      clearTimeout(VpnKeepAlive.rearmTimerId);
      VpnKeepAlive.rearmTimerId = -1;
    }
  }

  private static clearSuspendRescue(): void {
    if (VpnKeepAlive.suspendRescueTimerId >= 0) {
      clearTimeout(VpnKeepAlive.suspendRescueTimerId);
      VpnKeepAlive.suspendRescueTimerId = -1;
    }
    VpnKeepAlive.suspendRescueAttempt = 0;
  }

  private static scheduleSuspendRescue(): void {
    if (!VpnKeepAlive.isWanted() || VpnKeepAlive.ctx === undefined) {
      return;
    }
    if (VpnKeepAlive.suspendRescueTimerId >= 0) {
      return;
    }
    if (VpnKeepAlive.suspendRescueAttempt >= SUSPEND_RESCUE_MAX) {
      return;
    }
    if (VpnKeepAlive.lastReapplyAt > 0
      && Date.now() - VpnKeepAlive.lastReapplyAt < 60000) {
      // 刚重新申请过仍被暂停，短时间内不要反复停/起长时任务
      VpnKeepAlive.logThrottled('长时任务刚重新申请仍被暂停，暂缓再次申请');
      return;
    }
    VpnKeepAlive.suspendRescueTimerId = setTimeout(() => {
      VpnKeepAlive.suspendRescueTimerId = -1;
      if (!VpnKeepAlive.suspended || !VpnKeepAlive.isWanted()) {
        return;
      }
      VpnKeepAlive.suspendRescueAttempt++;
      VpnKeepAlive.log('长时任务仍处于暂停态，第 '
        + VpnKeepAlive.suspendRescueAttempt.toString() + ' 次重新申请');
      VpnKeepAlive.reapplySuspendedTask(true);
    }, SUSPEND_RESCUE_DELAY_MS);
  }

  /** 定期静默刷新长时任务，降低被系统按「长时间未更新」回收的概率（系统保证不响铃）。 */
  private static startTaskRefresh(): void {
    VpnKeepAlive.stopTaskRefresh();
    VpnKeepAlive.refreshTimerId = setInterval(() => {
      VpnKeepAlive.refreshTask();
    }, TASK_REFRESH_INTERVAL_MS);
  }

  private static stopTaskRefresh(): void {
    if (VpnKeepAlive.refreshTimerId >= 0) {
      clearInterval(VpnKeepAlive.refreshTimerId);
      VpnKeepAlive.refreshTimerId = -1;
    }
  }

  private static async refreshTask(force: boolean = false): Promise<void> {
    if (!VpnKeepAlive.active || VpnKeepAlive.taskKind !== 'dataTransfer') {
      return;
    }
    if (VpnKeepAlive.suspended && !force) {
      return;
    }
    let ctx = VpnKeepAlive.ctx;
    if (ctx === undefined) {
      return;
    }
    try {
      let res: backgroundTaskManager.ContinuousTaskNotification =
        await backgroundTaskManager.updateBackgroundRunning(ctx, ['dataTransfer']);
      if (res !== undefined && res !== null) {
        if (res.notificationId >= 0) {
          VpnKeepAlive.notificationId = res.notificationId;
        }
        if (res.continuousTaskId !== undefined) {
          VpnKeepAlive.continuousTaskId = res.continuousTaskId;
        }
      }
    } catch (e) {
      VpnKeepAlive.logThrottled('刷新长时任务失败: ' + JSON.stringify(e));
    }
  }

  private static scheduleRearm(): void {
    if (!VpnKeepAlive.isWanted() || VpnKeepAlive.ctx === undefined) {
      return;
    }
    if (VpnKeepAlive.rearmTimerId >= 0) {
      return;
    }
    let idx: number = VpnKeepAlive.rearmAttempt;
    if (idx >= REARM_DELAYS_MS.length) {
      idx = REARM_DELAYS_MS.length - 1;
    }
    if (idx < 0) {
      idx = 0;
    }
    let delay: number = REARM_DELAYS_MS[idx];
    VpnKeepAlive.rearmAttempt++;
    VpnKeepAlive.rearmTimerId = setTimeout(() => {
      VpnKeepAlive.rearmTimerId = -1;
      if (VpnKeepAlive.isWanted() && !VpnKeepAlive.active && !VpnKeepAlive.starting
        && !VpnKeepAlive.suspended) {
        VpnKeepAlive.ensure();
      }
    }, delay);
  }

  private static startProgress(): void {
    VpnKeepAlive.stopProgress();
    if (VpnKeepAlive.taskKind !== 'dataTransfer' || VpnKeepAlive.notificationId < 0) {
      return;
    }
    // 立即推一帧实况窗，让系统长时任务通知切换到可更新进度的实况窗形态
    VpnKeepAlive.progressFirstTimerId = setTimeout(() => {
      VpnKeepAlive.progressFirstTimerId = -1;
      VpnKeepAlive.publishProgress();
    }, PROGRESS_FIRST_DELAY_MS);
    // 参考 ClashMate：每 2 秒刷新一次流量，避免系统按“空闲”暂停长时任务
    VpnKeepAlive.progressTimerId = setInterval(() => {
      VpnKeepAlive.publishProgress();
    }, PROGRESS_INTERVAL_MS);
  }

  private static stopProgress(): void {
    if (VpnKeepAlive.progressFirstTimerId >= 0) {
      clearTimeout(VpnKeepAlive.progressFirstTimerId);
      VpnKeepAlive.progressFirstTimerId = -1;
    }
    if (VpnKeepAlive.progressTimerId >= 0) {
      clearInterval(VpnKeepAlive.progressTimerId);
      VpnKeepAlive.progressTimerId = -1;
    }
  }

  private static progressText(): string {
    let sentinel: number = VpnKeepAlive.sessionStartedAt;
    if (sentinel <= 0) {
      return 'VPN 已连接';
    }
    let elapsed: number = Date.now() - sentinel;
    if (elapsed < 0) {
      elapsed = 0;
    }
    let sec: number = Math.floor(elapsed / 1000);
    let hh: number = Math.floor(sec / 3600);
    let mm: number = Math.floor((sec % 3600) / 60);
    let ss: number = sec % 60;
    let mmText: string = mm < 10 ? '0' + mm.toString() : mm.toString();
    let ssText: string = ss < 10 ? '0' + ss.toString() : ss.toString();
    if (hh > 0) {
      return 'VPN 已连接 ' + hh.toString() + ':' + mmText + ':' + ssText;
    }
    return 'VPN 已连接 ' + mmText + ':' + ssText;
  }

  private static formatBytes(bytes: number): string {
    if (bytes >= 1024 * 1024 * 1024) {
      return (bytes / (1024 * 1024 * 1024)).toFixed(1) + ' GB';
    }
    if (bytes >= 1024 * 1024) {
      return (bytes / (1024 * 1024)).toFixed(1) + ' MB';
    }
    if (bytes >= 1024) {
      return (bytes / 1024).toFixed(1) + ' KB';
    }
    return bytes.toString() + ' B';
  }

  private static async readTraffic(): Promise<void> {
    try {
      let rx: number = await statistics.getIfaceRxBytes(TUN_NAME);
      let tx: number = await statistics.getIfaceTxBytes(TUN_NAME);
      if (VpnKeepAlive.trafficBaseRx < 0 || VpnKeepAlive.trafficBaseTx < 0
        || rx < VpnKeepAlive.trafficBaseRx || tx < VpnKeepAlive.trafficBaseTx) {
        VpnKeepAlive.trafficBaseRx = rx;
        VpnKeepAlive.trafficBaseTx = tx;
        VpnKeepAlive.trafficRx = 0;
        VpnKeepAlive.trafficTx = 0;
        return;
      }
      VpnKeepAlive.trafficRx = rx - VpnKeepAlive.trafficBaseRx;
      VpnKeepAlive.trafficTx = tx - VpnKeepAlive.trafficBaseTx;
    } catch (e) {
      // TUN 尚未就绪时保持上一帧计数
    }
  }

  private static async publishProgress(): Promise<void> {
    if (!VpnKeepAlive.active || VpnKeepAlive.taskKind !== 'dataTransfer') {
      return;
    }
    let id: number = VpnKeepAlive.notificationId;
    if (id < 0 || VpnKeepAlive.publishingProgress) {
      return;
    }
    // 防止上一帧 publish 尚未完成时叠加下一次调用
    VpnKeepAlive.publishingProgress = true;
    try {
      await VpnKeepAlive.readTraffic();
      let line: string = VpnKeepAlive.progressText() + ' · ↑ '
        + VpnKeepAlive.formatBytes(VpnKeepAlive.trafficTx) + ' ↓ '
        + VpnKeepAlive.formatBytes(VpnKeepAlive.trafficRx);
      let title: string = VpnKeepAlive.nodeName.length > 0 ? 'v2rayH · ' + VpnKeepAlive.nodeName : 'v2rayH';
      // 系统要求更新实况窗长时任务通知时必须携带 template（否则报 401
      // “Owner must has template to update”）。
      // progressValue 不能到 100，否则系统会判定传输已完成并结束实况窗，
      // 下一次刷新又会重建实况窗而重新响铃；这里在 1~99 之间循环。
      let elapsedSec: number = Math.floor((Date.now() - VpnKeepAlive.sessionStartedAt) / 1000);
      if (elapsedSec < 0) {
        elapsedSec = 0;
      }
      let progressValue: number = 1 + (elapsedSec % 99);
      let data: Record<string, Object> = {};
      data['title'] = title;
      data['fileName'] = line;
      data['progressValue'] = progressValue;
      let request: notificationManager.NotificationRequest = {
        id: id,
        notificationSlotType: VpnKeepAlive.slotType,
        content: {
          notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_SYSTEM_LIVE_VIEW,
          systemLiveView: {
            typeCode: LIVE_VIEW_TYPE_CODE,
            title: title,
            text: line
          }
        },
        template: {
          name: LIVE_VIEW_TEMPLATE,
          data: data
        }
      };
      await notificationManager.publish(request);
    } catch (e) {
      VpnKeepAlive.logThrottled('更新保活实况窗进度失败: ' + JSON.stringify(e));
    } finally {
      VpnKeepAlive.publishingProgress = false;
    }
  }

  private static log(msg: string): void {
    console.info('VpnKeepAlive: ' + msg);
    if (VpnKeepAlive.logger !== undefined) {
      try {
        VpnKeepAlive.logger(msg);
      } catch (e) {
        console.error('VpnKeepAlive logger failed: ' + JSON.stringify(e));
      }
    }
  }

  private static logThrottled(msg: string): void {
    let now: number = Date.now();
    if (now - VpnKeepAlive.lastLogAt < LOG_THROTTLE_MS) {
      return;
    }
    VpnKeepAlive.lastLogAt = now;
    VpnKeepAlive.log(msg);
  }
}
