import { HdsTabs, HdsTabsController, hdsMaterial } from '@kit.UIDesignKit';
import { AppState } from '../common/AppState';
import { HomeTab } from '../view/HomeTab';
import { ConfigTab } from '../view/ConfigTab';
import { SettingsTab } from '../view/SettingsTab';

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
  private tabsController: HdsTabsController = new HdsTabsController();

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
  }
}
