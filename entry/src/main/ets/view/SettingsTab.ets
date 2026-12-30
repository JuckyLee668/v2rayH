import { AppState } from '../common/AppState';
import { AppTheme } from '../common/AppTheme';
import { PcTray } from '../common/PcTray';

const SET_NAV: number = 0;
const SET_BACKUP: number = 1;
const SET_ABOUT: number = 2;
const SET_APPEARANCE: number = 3;
const SET_CONN: number = 4;
const SET_LOGS: number = 5;
const SET_SPEED: number = 6;

@Component
export struct SettingsTab {
  @ObjectLink app: AppState;
  @StorageProp('themeRev') themeRev: number = 0;
  @Prop @Watch('onResetTick') resetTick: number = 0;
  @Prop @Watch('onBackTick') backTick: number = 0;
  @StorageProp('topRectHeight') topRectPx: number = 0;
  @StorageProp('bottomRectHeight') bottomRectPx: number = 0;
  @State @Watch('syncNavDepth') sub: number = SET_NAV;
  @State logKind: number = 0;
  @State logContent: string[] = [];
  @State isPc: boolean = PcTray.isPc();

  private loadLog(): void {
    let text = this.app.logText(this.logKind);
    this.logContent = text.length > 0 ? text.split('\n') : [];
  }

  onResetTick(): void {
    this.sub = SET_NAV;
  }

  syncNavDepth(): void {
    this.app.settingsDepth = this.sub !== SET_NAV ? 1 : 0;
  }

  onBackTick(): void {
    if (this.sub !== SET_NAV) {
      this.sub = SET_NAV;
    }
  }

  private subTitle(): string {
    if (this.sub === SET_APPEARANCE) {
      return '外观';
    }
    if (this.sub === SET_BACKUP) {
      return '备份与还原';
    }
    if (this.sub === SET_ABOUT) {
      return '关于';
    }
    if (this.sub === SET_CONN) {
      return '连接';
    }
    if (this.sub === SET_LOGS) {
      return '运行日志';
    }
    if (this.sub === SET_SPEED) {
      return '测速';
    }
    return '设置';
  }

  @Builder
  topHeader() {
    Column() {
      Row() {
        if (this.sub !== SET_NAV) {
          Row() {
            SymbolGlyph($r('sys.symbol.chevron_left'))
              .fontSize(22)
              .fontColor([AppTheme.TEXT])
            Text('返回')
              .fontSize(15)
              .fontColor(AppTheme.TEXT)
              .margin({ left: 2 })
          }
          .height(36)
          .alignItems(VerticalAlign.Center)
          .onClick(() => {
            this.sub = SET_NAV;
          })
        }

        Text(this.subTitle())
          .fontSize(this.sub === SET_NAV ? 28 : 15)
          .fontWeight(this.sub === SET_NAV ? FontWeight.Bold : FontWeight.Medium)
          .fontColor(AppTheme.TEXT)
          .layoutWeight(1)
          .textAlign(this.sub === SET_NAV ? TextAlign.Start : TextAlign.End)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text(this.subDesc())
        .fontSize(12)
        .fontColor(AppTheme.TEXT_SUB)
        .margin({ top: 4 })
        .width('100%')
        .textAlign(this.sub === SET_NAV ? TextAlign.Start : TextAlign.End)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  navRow(icon: Resource, title: string, desc: string, target: number) {
    Row({ space: 12 }) {
      SymbolGlyph(icon)
        .fontSize(22)
        .fontColor([AppTheme.PRIMARY])

      Column() {
        Text(title)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppTheme.TEXT)
        Text(desc)
          .fontSize(11)
          .fontColor(AppTheme.TEXT_SUB)
          .margin({ top: 3 })
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      SymbolGlyph($r('sys.symbol.chevron_forward'))
        .fontSize(16)
        .fontColor([AppTheme.TEXT_WEAK])
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({ left: 16, right: 16, top: 15, bottom: 15 })
    .backgroundColor(AppTheme.CARD_BG)
    .borderRadius(AppTheme.CARD_RADIUS)
    .shadow({ radius: 14, color: '#10000000', offsetY: 3 })
    .onClick(() => {
      this.sub = target;
      if (target === SET_LOGS) {
        this.loadLog();
      }
    })
  }

  @Builder
  navPage() {
    Column({ space: 12 }) {
      this.navRow($r('sys.symbol.paintbrush_pointed_filled_circle'), '外观', '深色模式与主题色 · ' + this.app.darkModeText(), SET_APPEARANCE)
      this.navRow($r('sys.symbol.arrow_2_circlepath'), '连接', '启动自动连接 · 故障转移', SET_CONN)
      this.navRow($r('sys.symbol.timer_circle_fill'), '测速', '包大小 ' + this.app.speedTestMB.toString() + 'MB · 并发 ' + this.app.speedTestConcurrency.toString() + ' · 延迟超时 ' + this.app.pingTimeoutSec.toString() + 's', SET_SPEED)
      this.navRow($r('sys.symbol.doc'), '备份与还原', '导出 / 导入配置', SET_BACKUP)
      this.navRow($r('sys.symbol.doc_plaintext'), '运行日志', '查看 VPN 与内核日志', SET_LOGS)
      this.navRow($r('sys.symbol.info_circle'), '关于', '版本与内核信息', SET_ABOUT)
    }
    .width('100%')
    .margin({ top: 18 })
  }

  @Builder
  infoRow(label: string, value: string) {
    Row() {
      Text(label)
        .fontSize(15)
        .fontColor(AppTheme.TEXT)
      Blank()
      Text(value)
        .fontSize(14)
        .fontColor(AppTheme.TEXT_SUB)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .constraintSize({ maxWidth: '62%' })
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({ left: 16, right: 16, top: 14, bottom: 14 })
  }

  @Builder
  dividerLine() {
    Divider()
      .strokeWidth(1)
      .color(AppTheme.DIVIDER)
      .margin({ left: 16, right: 16 })
  }

  @Builder
  aboutPage() {
    Column() {
      Column() {
        this.infoRow('应用名称', 'v2rayH')
        this.dividerLine()
        this.infoRow('版本', this.app.appVersion)
        this.dividerLine()
        this.infoRow('内核', 'libxray (Xray-core + sing-box)')
        this.dividerLine()
        this.infoRow('Xray 版本', this.app.coreVersion.length > 0 ? this.app.coreVersion : '未知')
        this.dividerLine()
        this.infoRow('sing-box 版本', this.app.singboxVersion.length > 0 ? this.app.singboxVersion : '未知')
        this.dividerLine()
        this.infoRow('目标 SDK', this.app.apiLevel())
      }
      .width('100%')
      .backgroundColor(AppTheme.CARD_BG)
      .borderRadius(AppTheme.CARD_RADIUS)
      .margin({ top: 18 })
      .shadow({ radius: 14, color: '#10000000', offsetY: 3 })

      Text('双内核：Xray 负责 tun 接管与路由，并承载 hy2 等协议；tuic / anytls 由 sing-box 经本机链式转发承载，版本号在编译期写入。')
        .fontSize(11)
        .fontColor(AppTheme.TEXT_WEAK)
        .width('100%')
        .margin({ top: 12, left: 4 })
        .maxLines(4)

      Text('订阅与节点仅保存在本机，不会上传')
        .fontSize(11)
        .fontColor(AppTheme.TEXT_WEAK)
        .width('100%')
        .textAlign(TextAlign.Center)
        .margin({ top: 12 })
    }
    .width('100%')
  }

  private subDesc(): string {
    if (this.sub === SET_APPEARANCE) {
      return '深色模式与主题色';
    }
    if (this.sub === SET_BACKUP) {
      return '导出 / 导入配置';
    }
    if (this.sub === SET_ABOUT) {
      return '版本与内核信息';
    }
    if (this.sub === SET_CONN) {
      return '启动自动连接与故障转移';
    }
    if (this.sub === SET_SPEED) {
      return '下载测速包大小';
    }
    if (this.sub === SET_LOGS) {
      return 'VPN 与内核运行日志';
    }
    return '备份数据与应用信息';
  }

  @Builder
  actionRow(icon: Resource, title: string, desc: string, danger: boolean, onTap: () => void) {
    Row({ space: 12 }) {
      SymbolGlyph(icon)
        .fontSize(20)
        .fontColor([danger ? AppTheme.DANGER : AppTheme.PRIMARY])

      Column() {
        Text(title)
          .fontSize(15)
          .fontColor(danger ? AppTheme.DANGER : AppTheme.TEXT)
        Text(desc)
          .fontSize(11)
          .fontColor(AppTheme.TEXT_SUB)
          .margin({ top: 2 })
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      SymbolGlyph($r('sys.symbol.chevron_forward'))
        .fontSize(15)
        .fontColor([AppTheme.TEXT_WEAK])
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({ left: 16, right: 16, top: 14, bottom: 14 })
    .onClick(() => {
      onTap();
    })
  }

  private toastResult(): void {
    let msg = this.app.status;
    if (msg.length === 0) {
      return;
    }
    this.getUIContext().getPromptAction().showToast({
      message: msg,
      duration: 2000,
      bottom: '35%'
    });
  }

  private confirmRestoreFile(): void {
    AlertDialog.show({
      title: '从文件还原',
      message: '还原会覆盖当前的订阅分组、节点与路由设置，确定继续？',
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '还原',
        fontColor: AppTheme.DANGER,
        action: () => {
          this.app.importBackup().then(() => {
            this.toastResult();
          });
        }
      }
    });
  }

  private confirmRestoreSnapshot(): void {
    AlertDialog.show({
      title: '还原本地快照',
      message: '将使用最近一次导出的本机快照覆盖当前配置，确定继续？',
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '还原',
        fontColor: AppTheme.DANGER,
        action: () => {
          this.app.restoreSnapshot();
          this.toastResult();
        }
      }
    });
  }

  private confirmClearAll(): void {
    AlertDialog.show({
      title: '清空本地节点与订阅',
      message: '将删除本机保存的全部分组与节点，不可恢复（已导出的备份文件不受影响）。确定继续？',
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '清空',
        fontColor: AppTheme.DANGER,
        action: () => {
          this.app.clearAll();
          this.toastResult();
        }
      }
    });
  }

  @Builder
  backupPage() {
    Column() {
      Column() {
        this.actionRow($r('sys.symbol.doc'), '备份到文件', '导出当前配置为 JSON 文件', false, () => {
          this.app.exportBackup();
        })
        Divider().strokeWidth(1).color(AppTheme.DIVIDER).margin({ left: 16, right: 16 })
        this.actionRow($r('sys.symbol.doc_plaintext'), '从文件还原', '选择备份文件并覆盖当前配置', false, () => {
          this.confirmRestoreFile();
        })
        if (this.app.hasLocalSnapshot()) {
          Divider().strokeWidth(1).color(AppTheme.DIVIDER).margin({ left: 16, right: 16 })
          this.actionRow($r('sys.symbol.arrow_counterclockwise'), '还原本地快照', '使用最近一次导出的本机快照', false, () => {
            this.confirmRestoreSnapshot();
          })
        }
      }
      .width('100%')
      .backgroundColor(AppTheme.CARD_BG)
      .borderRadius(AppTheme.CARD_RADIUS)
      .margin({ top: 18 })
      .shadow({ radius: 14, color: '#10000000', offsetY: 3 })

      Text('备份包含订阅分组、节点、路由与资源地址；还原后会覆盖当前配置。')
        .fontSize(11)
        .fontColor(AppTheme.TEXT_WEAK)
        .width('100%')
        .margin({ top: 12, left: 4 })
        .maxLines(3)

      if (this.app.status.length > 0) {
        Text(this.app.status)
          .fontSize(11)
          .fontColor(AppTheme.PRIMARY)
          .width('100%')
          .margin({ top: 8, left: 4 })
          .maxLines(3)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }

      Column() {
        this.actionRow($r('sys.symbol.trash'), '清空本地节点与订阅', '删除本机保存的全部节点，不可恢复', true, () => {
          this.confirmClearAll();
        })
      }
      .width('100%')
      .backgroundColor(AppTheme.CARD_BG)
      .borderRadius(AppTheme.CARD_RADIUS)
      .margin({ top: 16 })
      .shadow({ radius: 14, color: '#10000000', offsetY: 3 })
    }
    .width('100%')
  }
  @Builder
  appearancePage() {
    Column() {
      Column() {
        Text('深色模式')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppTheme.TEXT)
          .width('100%')
        Flex({ wrap: FlexWrap.Wrap }) {
          SetChoiceChip({ label: '跟随系统', active: this.app.darkMode === 0, onPick: () => {
            this.app.setDarkMode(0);
          } })
          SetChoiceChip({ label: '浅色', active: this.app.darkMode === 1, onPick: () => {
            this.app.setDarkMode(1);
          } })
          SetChoiceChip({ label: '深色', active: this.app.darkMode === 2, onPick: () => {
            this.app.setDarkMode(2);
          } })
        }
        .width('100%')
        .margin({ top: 4 })

        Divider()
          .strokeWidth(1)
          .color(AppTheme.DIVIDER)
          .margin({ top: 14, bottom: 14 })

        Text('主题色')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppTheme.TEXT)
          .width('100%')
        Row() {
          SetAccentDot({ accentColor: '#0a59f7', selected: this.app.accentIndex === 0, onPick: () => {
            this.app.setAccent(0);
          } })
          SetAccentDot({ accentColor: '#34c759', selected: this.app.accentIndex === 1, onPick: () => {
            this.app.setAccent(1);
          } })
          SetAccentDot({ accentColor: '#7b61ff', selected: this.app.accentIndex === 2, onPick: () => {
            this.app.setAccent(2);
          } })
          SetAccentDot({ accentColor: '#ff8a00', selected: this.app.accentIndex === 3, onPick: () => {
            this.app.setAccent(3);
          } })
          SetAccentDot({ accentColor: '#ff3b30', selected: this.app.accentIndex === 4, onPick: () => {
            this.app.setAccent(4);
          } })
        }
        .width('100%')
        .margin({ top: 12 })
      }
      .width('100%')
      .padding(16)
      .backgroundColor(AppTheme.CARD_BG)
      .borderRadius(AppTheme.CARD_RADIUS)
      .margin({ top: 18 })
      .shadow({ radius: 14, color: '#10000000', offsetY: 3 })

      Text('主题色用于按钮、选中态与强调文字；切换深色模式会同时替换整体配色。')
        .fontSize(11)
        .fontColor(AppTheme.TEXT_WEAK)
        .width('100%')
        .margin({ top: 12, left: 4 })
        .maxLines(3)
    }
    .width('100%')
  }

  @Builder
  connPage() {
    Column() {
      Column() {
        Row() {
          Column() {
            Text('启动时自动连接')
              .fontSize(14)
              .fontColor(AppTheme.TEXT)
            Text('打开应用后自动连接上次的节点')
              .fontSize(11)
              .fontColor(AppTheme.TEXT_SUB)
              .margin({ top: 2 })
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          Toggle({ type: ToggleType.Switch, isOn: this.app.autoConnect })
            .onChange((v: boolean) => {
              this.app.setAutoConnect(v);
            })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .padding({ left: 16, right: 16, top: 13, bottom: 13 })

        Divider()
          .strokeWidth(1)
          .color(AppTheme.DIVIDER)

        Row() {
          Column() {
            Text('故障转移')
              .fontSize(14)
              .fontColor(AppTheme.TEXT)
            Text('节点不可用时自动切换到下一节点')
              .fontSize(11)
              .fontColor(AppTheme.TEXT_SUB)
              .margin({ top: 2 })
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          Toggle({ type: ToggleType.Switch, isOn: this.app.failover })
            .onChange((v: boolean) => {
              this.app.setFailover(v);
            })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .padding({ left: 16, right: 16, top: 13, bottom: 13 })

        if (this.isPc) {
          Divider()
            .strokeWidth(1)
            .color(AppTheme.DIVIDER)

          Row() {
            Column() {
              Text('关闭时最小化到托盘')
                .fontSize(14)
                .fontColor(AppTheme.TEXT)
              Text('点击窗口关闭按钮时直接隐藏到系统托盘，双击托盘图标恢复界面')
                .fontSize(11)
                .fontColor(AppTheme.TEXT_SUB)
                .margin({ top: 2 })
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)

            Toggle({ type: ToggleType.Switch, isOn: this.app.closeToTray })
              .onChange((v: boolean) => {
                this.app.setCloseToTray(v);
              })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
          .padding({ left: 16, right: 16, top: 13, bottom: 13 })
        }
      }
      .width('100%')
      .backgroundColor(AppTheme.CARD_BG)
      .borderRadius(AppTheme.CARD_RADIUS)
      .margin({ top: 18 })
      .shadow({ radius: 14, color: '#10000000', offsetY: 3 })

      Text('开启故障转移后，连接期间每 45 秒检测一次当前节点，连续 2 次不可达时自动切换到下一节点；切换后冷却 2 分钟再继续检测，所有节点均不可用时停止切换。\n连接期间会自动申请数据传输长时任务保活，避免 VPN 扩展被系统冻结。通知栏会显示常驻提醒，删除通知即停止本次连接的保活；断开连接时自动取消。')
        .fontSize(11)
        .fontColor(AppTheme.TEXT_WEAK)
        .width('100%')
        .margin({ top: 12, left: 4 })
        .maxLines(8)
    }
    .width('100%')
  }

  @Builder
  speedPage() {
    Column() {
      Column() {
        Text('下载测速包大小')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppTheme.TEXT)
          .width('100%')
        Text('每个节点测速时最多下载的数据量，当前 ' + this.app.speedTestMB.toString() + 'MB')
          .fontSize(11)
          .fontColor(AppTheme.TEXT_SUB)
          .margin({ top: 4 })
          .width('100%')
        Flex({ wrap: FlexWrap.Wrap }) {
          SetChoiceChip({ label: '20MB', active: this.app.speedTestMB === 20, onPick: () => {
            this.app.setSpeedTestMB(20);
          } })
          SetChoiceChip({ label: '50MB', active: this.app.speedTestMB === 50, onPick: () => {
            this.app.setSpeedTestMB(50);
          } })
          SetChoiceChip({ label: '100MB', active: this.app.speedTestMB === 100, onPick: () => {
            this.app.setSpeedTestMB(100);
          } })
          SetChoiceChip({ label: '200MB', active: this.app.speedTestMB === 200, onPick: () => {
            this.app.setSpeedTestMB(200);
          } })
          SetChoiceChip({ label: '500MB', active: this.app.speedTestMB === 500, onPick: () => {
            this.app.setSpeedTestMB(500);
          } })
        }
        .width('100%')
        .margin({ top: 4 })
      }
      .width('100%')
      .padding(16)
      .backgroundColor(AppTheme.CARD_BG)
      .borderRadius(AppTheme.CARD_RADIUS)
      .margin({ top: 18 })
      .shadow({ radius: 14, color: '#10000000', offsetY: 3 })

      Column() {
        Text('同时测速节点数')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppTheme.TEXT)
          .width('100%')
        Text('节点多时并发测速可大幅缩短总耗时，当前 ' + this.app.speedTestConcurrency.toString() + ' 个')
          .fontSize(11)
          .fontColor(AppTheme.TEXT_SUB)
          .margin({ top: 4 })
          .width('100%')
        Flex({ wrap: FlexWrap.Wrap }) {
          SetChoiceChip({ label: '1（逐个，最准）', active: this.app.speedTestConcurrency === 1, onPick: () => {
            this.app.setSpeedTestConcurrency(1);
          } })
          SetChoiceChip({ label: '2', active: this.app.speedTestConcurrency === 2, onPick: () => {
            this.app.setSpeedTestConcurrency(2);
          } })
          SetChoiceChip({ label: '3', active: this.app.speedTestConcurrency === 3, onPick: () => {
            this.app.setSpeedTestConcurrency(3);
          } })
          SetChoiceChip({ label: '4', active: this.app.speedTestConcurrency === 4, onPick: () => {
            this.app.setSpeedTestConcurrency(4);
          } })
          SetChoiceChip({ label: '6', active: this.app.speedTestConcurrency === 6, onPick: () => {
            this.app.setSpeedTestConcurrency(6);
          } })
        }
        .width('100%')
        .margin({ top: 4 })
      }
      .width('100%')
      .padding(16)
      .backgroundColor(AppTheme.CARD_BG)
      .borderRadius(AppTheme.CARD_RADIUS)
      .margin({ top: 14 })
      .shadow({ radius: 14, color: '#10000000', offsetY: 3 })

      Column() {
        Text('延迟测试超时')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppTheme.TEXT)
          .width('100%')
        Text('测延迟时每个节点的最长等待时间，当前 ' + this.app.pingTimeoutSec.toString() + ' 秒')
          .fontSize(11)
          .fontColor(AppTheme.TEXT_SUB)
          .margin({ top: 4 })
          .width('100%')
        Flex({ wrap: FlexWrap.Wrap }) {
          SetChoiceChip({ label: '3秒', active: this.app.pingTimeoutSec === 3, onPick: () => {
            this.app.setPingTimeoutSec(3);
          } })
          SetChoiceChip({ label: '5秒', active: this.app.pingTimeoutSec === 5, onPick: () => {
            this.app.setPingTimeoutSec(5);
          } })
          SetChoiceChip({ label: '10秒', active: this.app.pingTimeoutSec === 10, onPick: () => {
            this.app.setPingTimeoutSec(10);
          } })
          SetChoiceChip({ label: '15秒', active: this.app.pingTimeoutSec === 15, onPick: () => {
            this.app.setPingTimeoutSec(15);
          } })
          SetChoiceChip({ label: '20秒', active: this.app.pingTimeoutSec === 20, onPick: () => {
            this.app.setPingTimeoutSec(20);
          } })
          SetChoiceChip({ label: '30秒', active: this.app.pingTimeoutSec === 30, onPick: () => {
            this.app.setPingTimeoutSec(30);
          } })
        }
        .width('100%')
        .margin({ top: 4 })
      }
      .width('100%')
      .padding(16)
      .backgroundColor(AppTheme.CARD_BG)
      .borderRadius(AppTheme.CARD_RADIUS)
      .margin({ top: 14 })
      .shadow({ radius: 14, color: '#10000000', offsetY: 3 })

      Text('包越大测速越准但耗时与流量消耗越多；先用 Cloudflare 测速文件，失败时回退 OVH。测速方法为先预热不计速、再测稳态速率，与 Speedtest 同类。并发大于 1 时多个节点同时下载会分抢带宽，测得的速率可能偏低，追求精确数值请选并发 1。延迟超时越短总耗时越短，但弱节点可能被误判为超时；测延迟时结果完成一个显示一个。')
        .fontSize(11)
        .fontColor(AppTheme.TEXT_WEAK)
        .width('100%')
        .margin({ top: 12, left: 4 })
        .maxLines(4)
    }
    .width('100%')
  }

  @Builder
  logPage() {
    Column() {
      Row() {
        SetChoiceChip({ label: 'VPN 日志', active: this.logKind === 0, onPick: () => {
          this.logKind = 0;
          this.loadLog();
        } })
        SetChoiceChip({ label: 'Xray 日志', active: this.logKind === 1, onPick: () => {
          this.logKind = 1;
          this.loadLog();
        } })

      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .margin({ top: 14 })

      Row() {
        Text('共 ' + this.logContent.length.toString() + ' 行 · ' + this.app.logMetaText(this.logKind) + ' · 最新在前')
          .fontSize(11)
          .fontColor(AppTheme.TEXT_WEAK)
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        Text('复制')
          .fontSize(12)
          .fontColor(AppTheme.PRIMARY)
          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
          .backgroundColor(AppTheme.CHIP_BG)
          .borderRadius(100)
          .onClick(() => {
            this.app.copyLog(this.logKind).then(() => {
              this.toastResult();
            });
          })
        Text('导出')
          .fontSize(12)
          .fontColor(AppTheme.PRIMARY)
          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
          .backgroundColor(AppTheme.CHIP_BG)
          .borderRadius(100)
          .margin({ left: 6 })
          .onClick(() => {
            this.app.exportLog(this.logKind).then(() => {
              this.toastResult();
            });
          })
        Text('刷新')
          .fontSize(12)
          .fontColor(AppTheme.PRIMARY)
          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
          .backgroundColor(AppTheme.CHIP_BG)
          .borderRadius(100)
          .margin({ left: 6 })
          .onClick(() => {
            this.loadLog();
          })
        Text('清空')
          .fontSize(12)
          .fontColor(AppTheme.DANGER)
          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
          .backgroundColor(AppTheme.CHIP_BG)
          .borderRadius(100)
          .margin({ left: 6 })
          .onClick(() => {
            this.app.clearLog(this.logKind);
            this.loadLog();
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .margin({ top: 10 })

      if (this.logContent.length === 0) {
        Column() {
          Text('暂无日志')
            .fontSize(13)
            .fontColor(AppTheme.TEXT_WEAK)
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        Scroll() {
          Column() {
            ForEach(this.logContent, (line: string, idx: number) => {
              Text(line)
                .fontSize(11)
                .fontColor(AppTheme.TEXT_SUB)
                .width('100%')
                .margin({ top: idx === 0 ? 12 : 6 })
                .textAlign(TextAlign.Start)
            }, (line: string, idx: number) => idx.toString() + '|' + line)
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding({ bottom: 12 })
        }
        .width('100%')
        .layoutWeight(1)
        .align(Alignment.Top)
        .scrollBar(BarState.Auto)
        .edgeEffect(EdgeEffect.None)
      }
    }
    .width('100%')
    .layoutWeight(1)
  }

  build() {
    Column() {
      ForEach([this.themeRev], (rev: number) => {
        Column() {
          this.topHeader()

          if (this.sub === SET_BACKUP) {
            this.backupPage()
          } else if (this.sub === SET_ABOUT) {
            this.aboutPage()
          } else if (this.sub === SET_APPEARANCE) {
            this.appearancePage()
          } else if (this.sub === SET_CONN) {
            this.connPage()
          } else if (this.sub === SET_SPEED) {
            this.speedPage()
          } else if (this.sub === SET_LOGS) {
            this.logPage()
          } else {
            this.navPage()
            Blank()
          }
        }
        .width('100%')
        .layoutWeight(1)
      }, (rev: number) => 'theme-' + rev.toString())
    }
    .width('100%')
    .height('100%')
    .padding({
      left: AppTheme.PAGE_GAP,
      right: AppTheme.PAGE_GAP,
      top: px2vp(this.topRectPx) + 8,
      bottom: px2vp(this.bottomRectPx) + AppTheme.BAR_RESERVE
    })
  }
}

@Component
struct SetChoiceChip {
  label: string = '';
  @Prop active: boolean = false;
  onPick: () => void = () => {};

  build() {
    Text(this.label)
      .fontSize(12)
      .fontColor(this.active ? Color.White : AppTheme.TEXT)
      .padding({ left: 12, right: 12, top: 7, bottom: 7 })
      .backgroundColor(this.active ? AppTheme.PRIMARY : AppTheme.CHIP_BG)
      .borderRadius(100)
      .margin({ right: 8, top: 6 })
      .onClick(() => {
        this.onPick();
      })
  }
}
@Component
struct SetAccentDot {
  accentColor: string = '';
  @Prop selected: boolean = false;
  onPick: () => void = () => {};

  build() {
    Stack() {
      Column()
        .width(26)
        .height(26)
        .backgroundColor(this.accentColor)
        .borderRadius(13)
    }
    .width(38)
    .height(38)
    .borderRadius(19)
    .border({ width: 2, color: this.selected ? this.accentColor : Color.Transparent })
    .margin({ right: 10 })
    .onClick(() => {
      this.onPick();
    })
  }
}
