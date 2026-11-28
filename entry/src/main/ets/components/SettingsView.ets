import { AppConstants } from '../common/Constants';
import { AppStore } from '../services/AppStore';
import { LockBadge, SwitchPill } from './CommonUi';

@ComponentV2
export struct SettingItemRow {
  @Param title: string = '';
  @Param subtitle: string = '';
  @Param value: string = '';
  @Param danger: boolean = false;
  @Param chevron: boolean = true;
  @Param accentValue: boolean = false;
  @Param last: boolean = false;
  @Param onTap: () => void = () => {};

  build() {
    Column() {
      Row({ space: 10 }) {
        Column({ space: 2 }) {
          Text(this.title)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.danger ? $r('app.color.record_red') : $r('app.color.text_primary'))
            .maxLines(1)
          if (this.subtitle.length > 0) {
            Text(this.subtitle)
              .fontSize(11.5)
              .fontColor($r('app.color.text_tertiary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        if (this.value.length > 0) {
          Text(this.value)
            .fontSize(12.5)
            .fontColor(this.accentValue ? $r('app.color.brand_primary') : $r('app.color.text_tertiary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .constraintSize({ maxWidth: 160 })
        }
        if (this.chevron) {
          Image($r('app.media.ic_chevron_right'))
            .width(16)
            .height(16)
            .fillColor($r('app.color.chevron'))
        }
      }
      .width('100%')
      .height(54)
      .padding({ left: 14, right: 12 })
      .onClick(() => this.onTap())

      if (!this.last) {
        Row()
          .width('100%')
          .height(0.5)
          .backgroundColor($r('app.color.border_hairline'))
          .margin({ left: 14 })
      }
    }
    .width('100%')
  }
}

@ComponentV2
export struct SettingToggleRow {
  @Param title: string = '';
  @Param subtitle: string = '';
  @Param isOn: boolean = false;
  @Param last: boolean = false;
  @Param onToggle: (value: boolean) => void = (value: boolean) => {};

  build() {
    Column() {
      Row({ space: 10 }) {
        Column({ space: 2 }) {
          Text(this.title)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
          if (this.subtitle.length > 0) {
            Text(this.subtitle)
              .fontSize(11.5)
              .fontColor($r('app.color.text_tertiary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        SwitchPill({ isOn: this.isOn, onToggle: (value: boolean) => this.onToggle(value) })
      }
      .width('100%')
      .height(54)
      .padding({ left: 14, right: 12 })

      if (!this.last) {
        Row()
          .width('100%')
          .height(0.5)
          .backgroundColor($r('app.color.border_hairline'))
          .margin({ left: 14 })
      }
    }
    .width('100%')
  }
}

@ComponentV2
export struct SettingsView {
  @Param store: AppStore = AppStore.getInstance();

  @Builder
  section(title: string, trailing: string) {
    Row() {
      Text(title)
        .fontSize(13)
        .fontColor($r('app.color.text_secondary'))
      Blank()
      if (trailing.length > 0) {
        Text(trailing)
          .fontSize(11.5)
          .fontColor($r('app.color.text_tertiary'))
      }
    }
    .width('100%')
    .height(36)
    .padding({ left: 4, right: 4 })
  }


  build() {
    Column() {
      Row({ space: 8 }) {
        Text('设置')
          .fontSize(26)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
          .letterSpacing(-0.4)
        LockBadge({ processing: this.store.processing, onTap: () => this.store.openSecuritySheet() })
      }
      .width('100%')
      .height(52)
      .padding({ left: 16, right: 16 })

      Scroll() {
        Column() {
          this.section('会员与服务', '')
          Column() {
            SettingItemRow({
              title: '密记会员',
              subtitle: this.store.isPro ? '无限时长 · 全套公文模板 · 无水印导出' : '免费版每月 120 分钟，升级解锁全部能力',
              value: this.store.proLabel,
              accentValue: this.store.isPro,
              last: true,
              onTap: () => this.store.openMembership()
            })
          }
          .width('100%')
          .borderRadius(16)
          .backgroundColor($r('app.color.bg_surface'))
          .border({ width: 0.5, color: $r('app.color.border_hairline') })
          .clip(true)

          this.section('通用', '')
          Column() {
            SettingToggleRow({
              title: '深色模式', subtitle: '实时切换全局浅色 / 深色主题',
              isOn: this.store.settings.themeMode === 'dark',
              onToggle: (value: boolean) => { this.store.setThemeMode(value ? 'dark' : 'light'); }
            })
            SettingToggleRow({
              title: '实况窗通知', subtitle: '状态栏胶囊展示录音时长与最新一句',
              isOn: this.store.settings.liveViewEnabled,
              onToggle: (value: boolean) => { this.store.toggleLiveView(); }
            })
            SettingToggleRow({
              title: '严格离线模式', subtitle: '物理阻断一切可选云端润色请求',
              isOn: this.store.settings.strictOffline,
              onToggle: (value: boolean) => { this.store.toggleStrictOffline(); }
            })
            SettingItemRow({
              title: '热词词库', subtitle: '提高专业术语识别率，最多 500 条',
              value: `${this.store.settings.hotWords.length} 条`, last: true,
              onTap: () => this.store.openHotwords()
            })
          }
          .width('100%')
          .borderRadius(16)
          .backgroundColor($r('app.color.bg_surface'))
          .border({ width: 0.5, color: $r('app.color.border_hairline') })
          .clip(true)

          this.section('隐私与数据安全', '端侧处理')
          Column() {
            SettingItemRow({
              title: '系统权限管理', subtitle: '麦克风、后台运行、日历、文件的最小权限清单',
              onTap: () => this.store.openPermissions()
            })
            SettingItemRow({
              title: '网络活动面板', subtitle: '近 30 天原文出站 0 B，仅 IAP 核验联网', value: '0 B',
              onTap: () => { this.store.openNetworkPanel(); }
            })
            SettingItemRow({
              title: '隐私合规弹窗预览', subtitle: '查看首次启动的隐私提示与协议入口',
              onTap: () => this.store.setDialog('consent')
            })
            SettingItemRow({
              title: '导出本地备份', subtitle: 'HUKS 加密归档记录与文稿，不含音频',
              value: this.store.settings.lastBackupAt > 0 ? '已备份' : '',
              onTap: () => { this.store.exportBackup(); }
            })
            SettingItemRow({
              title: '抹除全部本地数据', subtitle: '不可逆销毁录音、转写、公文与密钥',
              danger: true, last: true, onTap: () => this.store.confirmWipe()
            })
          }
          .width('100%')
          .borderRadius(16)
          .backgroundColor($r('app.color.bg_surface'))
          .border({ width: 0.5, color: $r('app.color.border_hairline') })
          .clip(true)

          this.section('关于与法律信息', AppConstants.VERSION_NAME)
          Column() {
            SettingItemRow({
              title: '用户协议', onTap: () => { this.store.openLegal('terms'); }
            })
            SettingItemRow({
              title: '隐私政策', subtitle: '收集范围、HUKS 本地加密、权限撤回方式',
              onTap: () => { this.store.openLegal('privacy'); }
            })
            SettingItemRow({
              title: '个人信息收集清单', onTap: () => { this.store.openLegal('collected'); }
            })
            SettingItemRow({
              title: '第三方信息共享清单', subtitle: '广告 SDK 0 接入 · 统计 SDK 0 接入',
              onTap: () => { this.store.openLegal('sdk'); }
            })
            SettingItemRow({
              title: '意见反馈', subtitle: '产品建议、公文模板与转写问题', last: true,
              onTap: () => this.store.openFeedback()
            })
          }
          .width('100%')
          .borderRadius(16)
          .backgroundColor($r('app.color.bg_surface'))
          .border({ width: 0.5, color: $r('app.color.border_hairline') })
          .clip(true)

          Text(`Version ${AppConstants.VERSION_NAME} (${AppConstants.VERSION_CODE}) · ${AppConstants.ICP}`)
            .fontSize(10.5)
            .fontColor($r('app.color.text_tertiary'))
            .textAlign(TextAlign.Center)
            .width('100%')
            .margin({ top: 24, bottom: 24 })
        }
        .width('100%')
        .padding({ left: 16, right: 16 })
      }
      .width('100%')
      .layoutWeight(1)
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.bg_canvas'))
  }
}
