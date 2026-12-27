import { HdsTabs, HdsTabsController, hdsMaterial } from '@kit.UIDesignKit';
import { AppState } from '../common/AppState';
import { HomeTab } from '../view/HomeTab';
import { ConfigTab } from '../view/ConfigTab';
import { SettingsTab } from '../view/SettingsTab';
import { PcTray } from '../common/PcTray';

@Entry
@Component
struct Index {
  @State app: AppState = new AppState();
  @State currentIndex: number = 0;
  @State configReset: number = 0;
  @State settingsReset: number = 0;
  @State homeBackTick: number = 0;
  @State configBackTick: number = 0;
  @State settingsBackTick: number = 0;
  @StorageProp('bottomRectHeight') bottomRectPx: number = 0;
  @StorageProp('systemDarkFlag') @Watch('onSystemDark') systemDarkFlag: boolean = false;
  @StorageProp('theme.pageBg') themedPageBg: string = '#f2f2f7';
  @StorageProp('theme.primary') themedPrimary: string = '#0a59f7';
  @StorageProp('theme.textSub') themedTextSub: string = '#8a8a8e';
  @StorageProp('pcCloseRequest') @Watch('onCloseRequest') closeRequest: boolean = false;
  @StorageProp('pcCloseToTray') closeToTrayPref: boolean = false;
  @State rememberCloseChoice: boolean = false;
  private tabsController: HdsTabsController = new HdsTabsController();

  onCloseRequest(): void {
    if (this.closeRequest) {
      this.rememberCloseChoice = this.closeToTrayPref;
    }
  }

  @Builder
  closeChoiceDialog() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
        .onClick(() => {
          PcTray.cancelCloseChoice();
        })

      Column() {
        Text('关闭 v2rayH')
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor('#181818')
          .width('100%')
        Text('您可以直接退出程序，或最小化到系统托盘继续后台运行（VPN 不会断开）。双击托盘图标可重新打开界面。')
          .fontSize(13)
          .fontColor('#5a5a5e')
          .width('100%')
          .margin({ top: 10 })
          .lineHeight(19)

        Row() {
          Checkbox({ name: 'rememberCloseChoice', group: 'closeChoice' })
            .select(this.rememberCloseChoice)
            .selectedColor(this.themedPrimary)
            .width(18)
            .height(18)
            .onChange((v: boolean) => {
              this.rememberCloseChoice = v;
            })
          Text('记住本次选择，不再询问')
            .fontSize(13)
            .fontColor('#3a3a3e')
            .margin({ left: 8 })
            .onClick(() => {
              this.rememberCloseChoice = !this.rememberCloseChoice;
            })
        }
        .width('100%')
        .margin({ top: 14 })
        .justifyContent(FlexAlign.Start)

        Row({ space: 12 }) {
          Button('退出程序')
            .layoutWeight(1)
            .height(38)
            .fontSize(14)
            .fontColor('#d93025')
            .backgroundColor('#f2f2f4')
            .onClick(() => {
              PcTray.resolveCloseChoice(true, this.rememberCloseChoice);
            })
          Button('最小化到托盘')
            .layoutWeight(1)
            .height(38)
            .fontSize(14)
            .fontColor(Color.White)
            .backgroundColor(this.themedPrimary)
            .onClick(() => {
              PcTray.resolveCloseChoice(false, this.rememberCloseChoice);
            })
        }
        .width('100%')
        .margin({ top: 18 })
      }
      .width('82%')
      .constraintSize({ maxWidth: 420 })
      .padding(22)
      .backgroundColor(Color.White)
      .borderRadius(20)
      .shadow({ radius: 30, color: '#33000000', offsetY: 8 })
    }
    .width('100%')
    .height('100%')
    .alignContent(Alignment.Center)
  }

  onSystemDark(): void {
    this.app.setSystemDark(this.systemDarkFlag);
  }

  onTabBarTap(index: number): void {
    if (index !== this.currentIndex) {
      return;
    }
    if (index === 1) {
      this.configReset = this.configReset + 1;
    } else if (index === 2) {
      this.settingsReset = this.settingsReset + 1;
    }
  }

  onBackPress(): boolean {
    if (this.currentIndex === 0 && this.app.homeDepth > 0) {
      this.homeBackTick = this.homeBackTick + 1;
      return true;
    }
    if (this.currentIndex === 1 && this.app.configDepth > 0) {
      this.configBackTick = this.configBackTick + 1;
      return true;
    }
    if (this.currentIndex === 2 && this.app.settingsDepth > 0) {
      this.settingsBackTick = this.settingsBackTick + 1;
      return true;
    }
    return false;
  }

  aboutToAppear(): void {
    let ctx = this.getUIContext().getHostContext();
    if (ctx !== undefined) {
      this.app.init(ctx);
      this.app.onAppStartVpnCheck();
      this.app.maybeAutoUpdateSubs();
    }
  }

  onPageShow(): void {
    this.app.onAppForeground();
  }

  @Builder
  tabItem(label: string, icon: Resource, idx: number) {
    Column({ space: 2 }) {
      SymbolGlyph(icon)
        .fontSize(22)
        .fontColor([this.currentIndex === idx ? this.themedPrimary : this.themedTextSub])
      Text(label)
        .fontSize(10)
        .fontColor(this.currentIndex === idx ? this.themedPrimary : this.themedTextSub)
        .fontWeight(this.currentIndex === idx ? FontWeight.Medium : FontWeight.Normal)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
  }

  build() {
    Stack() {
    Column() {
      HdsTabs({ barPosition: BarPosition.End, controller: this.tabsController }) {
        TabContent() {
          HomeTab({ app: this.app, backTick: this.homeBackTick })
        }
        .tabBar(this.tabItem('主页', $r('sys.symbol.house'), 0))

        TabContent() {
          ConfigTab({ app: this.app, resetTick: this.configReset, backTick: this.configBackTick })
        }
        .tabBar(this.tabItem('配置', $r('sys.symbol.slider_horizontal_2'), 1))

        TabContent() {
          SettingsTab({ app: this.app, resetTick: this.settingsReset, backTick: this.settingsBackTick })
        }
        .tabBar(this.tabItem('设置', $r('sys.symbol.gearshape'), 2))
      }
      .width('100%')
      .layoutWeight(1)
      .backgroundColor(this.themedPageBg)
      .barMode(BarMode.Fixed)
      .barHeight(56)
      .barOverlap(true)
      .vertical(false)
      .scrollable(false)
      .animationDuration(0)
      .barFloatingStyle({
        systemMaterialEffect: {
          materialType: hdsMaterial.MaterialType.ADAPTIVE,
          materialLevel: hdsMaterial.MaterialLevel.ADAPTIVE
        }
      })
      .padding({ bottom: px2vp(this.bottomRectPx) })
      .onTabBarClick((index: number) => {
        this.onTabBarTap(index);
      })
      .onChange((index: number) => {
        this.currentIndex = index;
      })
    }
    .width('100%')
    .height('100%')

      if (this.closeRequest) {
        this.closeChoiceDialog()
      }
    }
    .width('100%')
    .height('100%')
    .alignContent(Alignment.Center)
  }
}
