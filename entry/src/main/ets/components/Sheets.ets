import { pasteboard } from '@kit.BasicServicesKit';
import { promptAction } from '@kit.ArkUI';
import { AppConstants } from '../common/Constants';
import { MarkdownLite, MdBlock } from '../common/Markdown';
import { AppStore } from '../services/AppStore';
import { DocTemplateMeta, IapPlan, MeetingRecord, NetworkAuditLog, PermissionRow, PolishChange, SpeakerProfile } from '../common/Types';
import { PrimaryButton, SheetTitleBar } from './CommonUi';

@ComponentV2
export struct Sheets {
  @Param store: AppStore = AppStore.getInstance();
  @Local hotWordInput: string = '';
  @Local feedbackText: string = '';

  private meetingById(id: string): MeetingRecord | null {
    for (let i = 0; i < this.store.meetings.length; i++) {
      if (this.store.meetings[i].id === id) return this.store.meetings[i];
    }
    return this.store.activeMeeting;
  }

  private polishChanges(): PolishChange[] {
    return this.store.polishPreview ? this.store.polishPreview.changes : [];
  }

  private polishMaskedText(): string {
    return this.store.polishPreview ? this.store.polishPreview.maskedText : '';
  }

  private polishRestoredText(): string {
    return this.store.polishPreview ? this.store.polishPreview.restoredText : '';
  }

  private polishMaskedCount(): number {
    return this.store.polishPreview ? this.store.polishPreview.maskedCount : 0;
  }

  private confidentialActionTitle(): string {
    const meeting: MeetingRecord | null = this.meetingById(this.store.meetingActionId);
    return meeting !== null && meeting.securityLevel === 'confidential' ? '取消涉密标记' : '标记为涉密';
  }

  @Builder
  kvRow(label: string, value: string, accent: boolean) {
    Row() {
      Text(label)
        .fontSize(13.5)
        .fontColor($r('app.color.text_secondary'))
      Blank()
      Text(value)
        .fontSize(13)
        .fontWeight(accent ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(accent ? $r('app.color.brand_primary') : $r('app.color.text_primary'))
    }
    .width('100%')
    .height(42)
    .padding({ left: 14, right: 14 })
    .backgroundColor($r('app.color.bg_surface'))
  }

  @Builder
  actionRow(title: string, subtitle: string, trailing: string, danger: boolean, onTap: () => void) {
    Row({ space: 10 }) {
      Column({ space: 2 }) {
        Text(title)
          .fontSize(14.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(danger ? $r('app.color.record_red') : $r('app.color.text_primary'))
        if (subtitle.length > 0) {
          Text(subtitle)
            .fontSize(11.5)
            .fontColor($r('app.color.text_tertiary'))
            .maxLines(1)
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      if (trailing.length > 0) {
        Text(trailing)
          .fontSize(12)
          .fontColor($r('app.color.brand_primary'))
      }
      Image($r('app.media.ic_chevron_right'))
        .width(16)
        .height(16)
        .fillColor($r('app.color.chevron'))
    }
    .width('100%')
    .height(54)
    .padding({ left: 14, right: 12 })
    .backgroundColor($r('app.color.bg_surface'))
    .onClick(() => onTap())
  }

  @Builder
  cardTitle(title: string) {
    Text(title)
      .fontSize(13)
      .fontColor($r('app.color.text_secondary'))
      .width('100%')
      .padding({ left: 4, top: 14, bottom: 6 })
  }

  @Builder
  securitySheet() {
    Column() {
      SheetTitleBar({ title: '端侧安全机制', onClose: () => this.store.closeSheet() })
      Scroll() {
        Column({ space: 0 }) {
          this.kvRow('语音识别引擎', 'Core Speech 离线模型', false)
          Row().width('100%').height(0.5).backgroundColor($r('app.color.border_hairline')).margin({ left: 14 })
          this.kvRow('存储加密算法', 'HUKS AES-256-GCM', false)
          Row().width('100%').height(0.5).backgroundColor($r('app.color.border_hairline')).margin({ left: 14 })
          this.kvRow('近 30 天原文出站', '0 B', true)
          Row().width('100%').height(0.5).backgroundColor($r('app.color.border_hairline')).margin({ left: 14 })
          this.kvRow('严格离线状态', this.store.settings.strictOffline ? '已开启' : '按需授权', false)

          Text('密记默认零网络请求（应用内购买除外）。录音分片每 10 秒加密落盘，崩溃或断电后可恢复；音频与文本都不会离开设备。')
            .fontSize(12.5)
            .lineHeight(20)
            .fontColor($r('app.color.text_tertiary'))
            .padding({ left: 14, right: 14, top: 14, bottom: 18 })
        }
        .width('100%')
        .borderRadius(14)
        .backgroundColor($r('app.color.bg_surface'))
        .border({ width: 0.5, color: $r('app.color.border_hairline') })
        .clip(true)
      }
      .align(Alignment.Top)
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .padding({ left: 20, right: 20 })
  }

  @Builder
  polishSheet() {
    Column() {
      SheetTitleBar({ title: '脱敏润色', onClose: () => this.store.closeSheet() })
      if (this.store.polishPreview === null) {
        Text('请先在「公文成稿」中生成纪要')
          .fontSize(13.5)
          .fontColor($r('app.color.text_secondary'))
          .padding(20)
      } else {
        Scroll() {
          Column({ space: 10 }) {
            Row({ space: 6 }) {
              Image($r('app.media.ic_shield')).width(16).height(16).fillColor($r('app.color.brand_primary'))
              Text('全程端侧处理 · 不产生任何网络请求')
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.brand_primary'))
              Blank()
              if (this.store.settings.strictOffline) {
                Text('严格离线')
                  .fontSize(10.5)
                  .fontColor($r('app.color.text_secondary'))
                  .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                  .borderRadius(4)
                  .backgroundColor($r('app.color.fill_quaternary'))
              }
            }
            .width('100%')

            Text(`已用占位符替换 ${this.polishMaskedCount()} 处敏感实体`)
              .fontSize(12)
              .fontColor($r('app.color.text_tertiary'))
              .width('100%')

            Text(this.polishMaskedText())
              .fontSize(12.5)
              .lineHeight(21)
              .fontColor($r('app.color.text_secondary'))
              .width('100%')
              .padding(12)
              .borderRadius(10)
              .backgroundColor($r('app.color.fill_quaternary'))
              .maxLines(6)
              .textOverflow({ overflow: TextOverflow.Ellipsis })

            if (this.polishChanges().length > 0) {
              Column({ space: 6 }) {
                ForEach(this.polishChanges(), (change: PolishChange, index: number) => {
                  Text(`${change.kind}：${change.before} → ${change.after}`)
                    .fontSize(12)
                    .fontColor($r('app.color.text_secondary'))
                    .width('100%')
                }, (change: PolishChange, index: number) => `${index}`)
              }
              .width('100%')
            }

            Column({ space: 6 }) {
              Text('润色预览')
                .fontSize(12)
                .fontColor($r('app.color.text_tertiary'))
                .width('100%')
              Text(this.polishRestoredText())
                .fontSize(12.5)
                .lineHeight(21)
                .fontColor($r('app.color.text_primary'))
                .width('100%')
                .padding(12)
                .borderRadius(10)
                .backgroundColor($r('app.color.brand_faint'))
                .maxLines(8)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .width('100%')

            PrimaryButton({
              label: '确认润色并回填', onTap: () => { this.store.acceptPolish(); }
            })
            Text('取消不会修改原文')
              .fontSize(11.5)
              .fontColor($r('app.color.text_tertiary'))
              .textAlign(TextAlign.Center)
              .width('100%')
              .onClick(() => this.store.closeSheet())
          }
          .width('100%')
          .padding({ bottom: 20 })
        }
      .align(Alignment.Top)
        .layoutWeight(1)
        .scrollBar(BarState.Off)
      }
    }
    .width('100%')
    .height('100%')
    .padding({ left: 20, right: 20 })
  }

  @Builder
  exportSheet() {
    Column() {
      SheetTitleBar({ title: '导出文稿', onClose: () => this.store.closeSheet() })
      Scroll() {
        Column({ space: 0 }) {
          this.exportRow('Word 公文 (.docx)', 'GB/T 9704 版式 · 仿宋三号 · 28pt 行距', 'docx')
          Row().width('100%').height(0.5).backgroundColor($r('app.color.border_hairline')).margin({ left: 14 })
          this.exportRow('PDF 归档 (.pdf)', 'A4 纸 · 中文字体 · 免费版含端侧水印', 'pdf')
          Row().width('100%').height(0.5).backgroundColor($r('app.color.border_hairline')).margin({ left: 14 })
          this.exportRow('纯文本 (.txt)', '纪要正文 + 转写时间轴', 'txt')

          Column({ space: 6 }) {
            Text('导出说明')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_secondary'))
            Text('免费版可导出 TXT 与带水印 PDF；无水印 Word 公文属于密记 Pro。导出文件生成在应用沙箱后，交给你选择分享或保存位置。')
              .fontSize(11.5)
              .lineHeight(19)
              .fontColor($r('app.color.text_tertiary'))
          }
          .width('100%')
          .padding(14)
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .borderRadius(14)
        .backgroundColor($r('app.color.bg_surface'))
        .border({ width: 0.5, color: $r('app.color.border_hairline') })
        .clip(true)
      }
      .align(Alignment.Top)
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .padding({ left: 20, right: 20 })
  }

  @Builder
  exportRow(title: string, subtitle: string, format: string) {
    Row({ space: 10 }) {
      Column({ space: 2 }) {
        Row({ space: 6 }) {
          Text(title)
            .fontSize(14.5)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
          if (format === 'docx' && !this.store.isPro) {
            Text('Pro')
              .fontSize(9.5)
              .fontColor($r('app.color.brand_primary'))
              .padding({ left: 4, right: 4, top: 1, bottom: 1 })
              .borderRadius(4)
              .backgroundColor($r('app.color.brand_soft'))
          }
        }
        Text(subtitle)
          .fontSize(11.5)
          .fontColor($r('app.color.text_tertiary'))
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      Button('分享')
        .height(30)
        .padding({ left: 12, right: 12 })
        .fontSize(12)
        .fontColor(Color.White)
        .backgroundColor($r('app.color.brand_primary'))
        .borderRadius(15)
        .onClick(() => {
          this.store.exportCurrent(format as 'docx' | 'pdf' | 'txt');
        })
      Button('保存')
        .height(30)
        .padding({ left: 12, right: 12 })
        .fontSize(12)
        .fontColor($r('app.color.text_secondary'))
        .backgroundColor($r('app.color.fill_quaternary'))
        .borderRadius(15)
        .onClick(() => {
          this.store.saveExport(format as 'docx' | 'pdf' | 'txt');
        })
    }
    .width('100%')
    .height(62)
    .padding({ left: 14, right: 12 })
    .backgroundColor($r('app.color.bg_surface'))
  }

  @Builder
  importSheet() {
    Column() {
      SheetTitleBar({ title: '导入音频', onClose: () => this.store.closeSheet() })
      Column({ space: 14 }) {
        Column({ space: 6 }) {
          Text('导入音频转写')
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
          Text('MVP 聚焦「录音 → 端侧转写 → 公文 → 导出」闭环。导入 m4a / mp3 / wav / mp4 与后台批量转写将在 V1.1 开放。')
            .fontSize(13)
            .lineHeight(21)
            .fontColor($r('app.color.text_secondary'))
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)

        Row({ space: 10 }) {
          Button('载入示例会议')
            .layoutWeight(1)
            .height(42)
            .fontSize(13)
            .fontColor($r('app.color.text_secondary'))
            .backgroundColor($r('app.color.fill_quaternary'))
            .borderRadius(12)
            .onClick(() => {
              this.store.closeSheet();
              this.store.loadDemo();
            })
          Button('直接开始录音')
            .layoutWeight(1)
            .height(42)
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(Color.White)
            .backgroundColor($r('app.color.brand_primary'))
            .borderRadius(12)
            .onClick(() => {
              this.store.closeSheet();
              this.store.startRecording('');
            })
        }
        .width('100%')
      }
      .width('100%')
      .padding(18)
      .borderRadius(16)
      .backgroundColor($r('app.color.bg_surface'))
      .border({ width: 0.5, color: $r('app.color.border_hairline') })
      .margin({ top: 8 })
    }
    .width('100%')
    .height('100%')
    .padding({ left: 20, right: 20 })
  }

  @Builder
  speakerSheet() {
    Column() {
      SheetTitleBar({ title: '发言人命名', onClose: () => this.store.closeSheet() })
      Column({ space: 14 }) {
        Text('重命名后会全局替换该发言人在本场会议中的姓名。')
          .fontSize(12.5)
          .lineHeight(20)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
        TextInput({ text: this.store.speakerEditingLabel, placeholder: '输入发言人姓名' })
          .height(44)
          .fontSize(14)
          .fontColor($r('app.color.text_primary'))
          .backgroundColor($r('app.color.bg_surface'))
          .borderRadius(12)
          .border({ width: 0.5, color: $r('app.color.border_hairline') })
          .onChange((value: string) => {
            this.store.speakerEditingLabel = value;
          })
        PrimaryButton({
          label: '保存姓名', onTap: () => {
            this.store.renameSpeaker(this.store.activeSpeakerId, this.store.speakerEditingLabel);
          }
        })
        Text('合并到其他发言人')
          .fontSize(12)
          .fontColor($r('app.color.text_tertiary'))
          .width('100%')
          .onClick(() => this.store.openSpeakerMerge(this.store.activeSpeakerId))
      }
      .width('100%')
      .padding(18)
      .borderRadius(16)
      .backgroundColor($r('app.color.bg_surface'))
      .border({ width: 0.5, color: $r('app.color.border_hairline') })
    }
    .width('100%')
    .height('100%')
    .padding({ left: 20, right: 20 })
  }

  @Builder
  speakerMergeSheet() {
    Column() {
      SheetTitleBar({ title: '合并发言人', onClose: () => this.store.closeSheet() })
      Text('把当前发言人合并到目标发言人，所有段落归属会一并更新。')
        .fontSize(12.5)
        .lineHeight(20)
        .fontColor($r('app.color.text_secondary'))
        .width('100%')
        .padding({ left: 20, right: 20, bottom: 10 })
      Scroll() {
        Column({ space: 0 }) {
          ForEach(this.store.speakers, (sp: SpeakerProfile) => {
            if (sp.id !== this.store.mergeSourceSpeakerId) {
              Column() {
              Row({ space: 8 }) {
                Text(`S${sp.speakerIndex}`)
                  .fontSize(10)
                  .fontWeight(FontWeight.Bold)
                  .fontColor($r('app.color.text_secondary'))
                Text(sp.label)
                  .fontSize(14)
                  .fontColor($r('app.color.text_primary'))
                Blank()
                Text('合并到此')
                  .fontSize(12)
                  .fontColor($r('app.color.brand_primary'))
              }
              .width('100%')
              .height(50)
              .padding({ left: 14, right: 14 })
              .backgroundColor($r('app.color.bg_surface'))
              .onClick(() => {
                this.store.mergeSpeaker(this.store.mergeSourceSpeakerId, sp.id);
              })
              Row().width('100%').height(0.5).backgroundColor($r('app.color.border_hairline')).margin({ left: 14 })
              }
              .width('100%')
            }
          }, (sp: SpeakerProfile) => sp.id)
        }
        .width('100%')
        .borderRadius(14)
        .backgroundColor($r('app.color.bg_surface'))
        .border({ width: 0.5, color: $r('app.color.border_hairline') })
        .clip(true)
      }
      .align(Alignment.Top)
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .padding({ left: 20, right: 20 })
  }

  @Builder
  membershipSheet() {
    Column() {
      SheetTitleBar({ title: '密记 Pro', onClose: () => this.store.closeSheet() })
      Scroll() {
        Column({ space: 12 }) {
          Column({ space: 4 }) {
            Text(this.store.isPro ? this.store.proLabel : '免费版')
              .fontSize(13)
              .fontColor(this.store.isPro ? $r('app.color.brand_primary') : $r('app.color.text_secondary'))
            Text('把「会议录音 → 规范公文」全流程留在设备里')
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_primary'))
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)

          Column({ space: 0 }) {
            this.kvRow('离线转写时长', '免费 120 分钟/月 · Pro 无限', false)
            Row().width('100%').height(0.5).backgroundColor($r('app.color.border_hairline')).margin({ left: 14 })
            this.kvRow('公文模板', '免费 2 套 · Pro 全套 7 套', false)
            Row().width('100%').height(0.5).backgroundColor($r('app.color.border_hairline')).margin({ left: 14 })
            this.kvRow('导出格式', '免费 TXT/水印 PDF · Pro 无水印', false)
            Row().width('100%').height(0.5).backgroundColor($r('app.color.border_hairline')).margin({ left: 14 })
            this.kvRow('热词与说话人', 'Pro 500 条 / 8 人', false)
          }
          .width('100%')
          .borderRadius(14)
          .backgroundColor($r('app.color.bg_surface'))
          .border({ width: 0.5, color: $r('app.color.border_hairline') })
          .clip(true)

          Row({ space: 10 }) {
            ForEach(this.store.iapPlans, (plan: IapPlan, index: number) => {
              Column({ space: 3 }) {
                Text(plan.title)
                  .fontSize(12)
                  .fontColor($r('app.color.text_secondary'))
                Text(plan.priceText)
                  .fontSize(22)
                  .fontWeight(FontWeight.Bold)
                  .fontColor($r('app.color.text_primary'))
                if (plan.originalPriceText.length > 0) {
                  Text(plan.originalPriceText)
                    .fontSize(11)
                    .fontColor($r('app.color.text_tertiary'))
                    .decoration({ type: TextDecorationType.LineThrough, color: $r('app.color.text_tertiary') })
                }
                Text(plan.badge)
                  .fontSize(9.5)
                  .fontColor(index === this.store.selectedPlanIndex
                    ? $r('app.color.brand_primary') : $r('app.color.text_tertiary'))
                  .maxLines(1)
              }
              .layoutWeight(1)
              .padding({ top: 12, bottom: 10 })
              .borderRadius(14)
              .backgroundColor(index === this.store.selectedPlanIndex
                ? $r('app.color.brand_faint') : $r('app.color.bg_surface'))
              .border({
                width: index === this.store.selectedPlanIndex ? 1.2 : 0.5,
                color: index === this.store.selectedPlanIndex
                  ? $r('app.color.brand_primary') : $r('app.color.border_hairline')
              })
              .onClick(() => this.store.selectPlan(index))
            }, (plan: IapPlan) => plan.productId)
          }
          .width('100%')

          if (!this.store.iapFromStore) {
            Text('当前未从应用市场拉取到商品价格，以上仅为本地占位，实际以华为收银台为准。')
              .fontSize(11)
              .lineHeight(17)
              .fontColor($r('app.color.text_tertiary'))
              .width('100%')
          }

          PrimaryButton({
            label: this.store.isPro ? '已开通密记 Pro' : '立即开通',
            loading: this.store.buying,
            disabled: this.store.isPro,
            onTap: () => { this.store.purchaseSelected(); }
          })
          Row({ space: 16 }) {
            Text('恢复购买')
              .fontSize(12.5)
              .fontColor($r('app.color.brand_primary'))
              .onClick(() => { this.store.restorePurchases(); })
            Text('《会员服务协议》')
              .fontSize(12.5)
              .fontColor($r('app.color.text_secondary'))
              .onClick(() => { this.store.openLegal('membership'); })
            Text('到期不删数据')
              .fontSize(11.5)
              .fontColor($r('app.color.text_tertiary'))
          }
          .width('100%')
          .justifyContent(FlexAlign.Center)
          .margin({ top: 4, bottom: 18 })
        }
        .width('100%')
        .padding({ top: 4 })
      }
      .align(Alignment.Top)
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .padding({ left: 20, right: 20 })
  }

  @Builder
  permissionsSheet() {
    Column() {
      SheetTitleBar({ title: '系统权限管理', onClose: () => this.store.closeSheet() })
      Scroll() {
        Column({ space: 0 }) {
          ForEach(this.store.permissionRows, (row: PermissionRow, index: number) => {
            Column() {
            Row({ space: 10 }) {
              Column({ space: 2 }) {
                Text(row.name)
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.text_primary'))
                Text(row.purpose)
                  .fontSize(11.5)
                  .lineHeight(18)
                  .fontColor($r('app.color.text_tertiary'))
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
              Text(row.state)
                .fontSize(11.5)
                .fontColor($r('app.color.brand_primary'))
            }
            .width('100%')
            .padding({ left: 14, right: 14, top: 10, bottom: 10 })
            .backgroundColor($r('app.color.bg_surface'))
            Row().width('100%').height(0.5).backgroundColor($r('app.color.border_hairline')).margin({ left: 14 })
            }
            .width('100%')
          }, (row: PermissionRow, index: number) => `${row.name}_${index}`)
          Text('所有权限均在对应功能被主动使用时申请，可随时前往系统设置撤回。拒绝麦克风时，导入与已有会议查看仍然可用。')
            .fontSize(12)
            .lineHeight(19)
            .fontColor($r('app.color.text_tertiary'))
            .padding(14)
        }
        .width('100%')
        .borderRadius(14)
        .backgroundColor($r('app.color.bg_surface'))
        .border({ width: 0.5, color: $r('app.color.border_hairline') })
        .clip(true)
      }
      .align(Alignment.Top)
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .padding({ left: 20, right: 20 })
  }

  @Builder
  legalSheet() {
    Column() {
      SheetTitleBar({ title: this.store.legalTitle, onClose: () => this.store.closeSheet() })
      Scroll() {
        Column({ space: 8 }) {
          ForEach(MarkdownLite.parse(this.store.legalMarkdown), (block: MdBlock) => {
            if (block.kind === 'blank') {
              Row().height(4)
            } else if (block.kind === 'h1') {
              Text(block.text).fontSize(20).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary')).width('100%')
            } else if (block.kind === 'h2') {
              Text(block.text).fontSize(15).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary')).width('100%').margin({ top: 8 })
            } else if (block.kind === 'h3') {
              Text(block.text).fontSize(13.5).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary')).width('100%')
            } else if (block.kind === 'bullet') {
              Row({ space: 6 }) {
                Text('•').fontSize(13).fontColor($r('app.color.text_secondary'))
                Text(block.text).fontSize(13).lineHeight(21).fontColor($r('app.color.text_secondary')).layoutWeight(1)
              }
              .width('100%')
              .alignItems(VerticalAlign.Top)
            } else {
              Text(block.text).fontSize(13).lineHeight(21).fontColor($r('app.color.text_secondary')).width('100%')
            }
          }, (block: MdBlock, index: number) => `${index}_${block.kind}`)
          Text('更新日期：2026-11-28')
            .fontSize(11)
            .fontColor($r('app.color.text_tertiary'))
            .width('100%')
            .margin({ top: 12, bottom: 20 })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }
      .align(Alignment.Top)
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .padding({ left: 20, right: 20 })
  }

  @Builder
  feedbackSheet() {
    Column() {
      SheetTitleBar({ title: '意见反馈', onClose: () => this.store.closeSheet() })
      Column({ space: 12 }) {
        Text('请简述遇到的问题、设备型号，或希望新增的公文模板。')
          .fontSize(12.5)
          .lineHeight(20)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
        TextArea({ text: this.feedbackText, placeholder: '例如：希望增加「请示」模板；Mate X6 上导出 Word 字体显示异常…' })
          .height(150)
          .fontSize(13.5)
          .fontColor($r('app.color.text_primary'))
          .backgroundColor($r('app.color.bg_surface'))
          .borderRadius(12)
          .border({ width: 0.5, color: $r('app.color.border_hairline') })
          .onChange((value: string) => { this.feedbackText = value; })
        Text('反馈邮箱：hello@zhongbei.tech')
          .fontSize(12)
          .fontColor($r('app.color.text_tertiary'))
          .width('100%')
        PrimaryButton({
          label: '复制反馈内容', onTap: () => {
            const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN,
              `${this.feedbackText}\n\n设备：HarmonyOS · 密记 ${AppConstants.VERSION_NAME}`);
            pasteboard.getSystemPasteboard().setDataSync(data);
            promptAction.showToast({ message: '已复制，可发送至 hello@zhongbei.tech' });
            this.store.closeSheet();
          }
        })
      }
      .width('100%')
      .padding(18)
      .borderRadius(16)
      .backgroundColor($r('app.color.bg_surface'))
      .border({ width: 0.5, color: $r('app.color.border_hairline') })
    }
    .width('100%')
    .height('100%')
    .padding({ left: 20, right: 20 })
  }

  @Builder
  networkSheet() {
    Column() {
      SheetTitleBar({ title: '网络活动面板', onClose: () => this.store.closeSheet() })
      Scroll() {
        Column({ space: 10 }) {
          Row({ space: 8 }) {
            Image($r('app.media.ic_shield')).width(18).height(18).fillColor($r('app.color.success'))
            Text('近 30 天原文出站 0 B')
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.success'))
            Blank()
            Text(this.store.settings.strictOffline ? '严格离线已开启' : '严格离线未开启')
              .fontSize(11)
              .fontColor($r('app.color.text_tertiary'))
          }
          .width('100%')
          .padding(14)
          .borderRadius(12)
          .backgroundColor($r('app.color.bg_surface'))

          Text('除华为 IAP 订阅核验外，密记不会发起任何网络请求；本面板只记录应用主动联网的审计事件，不记录原文。')
            .fontSize(12)
            .lineHeight(19)
            .fontColor($r('app.color.text_tertiary'))
            .width('100%')

          if (this.store.auditLogs.length === 0) {
            Text('暂无联网记录')
              .fontSize(12.5)
              .fontColor($r('app.color.text_tertiary'))
              .width('100%')
              .padding(14)
              .borderRadius(10)
              .backgroundColor($r('app.color.fill_quaternary'))
          } else {
            ForEach(this.store.auditLogs, (log: NetworkAuditLog, index: number) => {
              Row({ space: 8 }) {
                Column({ space: 2 }) {
                  Text(log.purpose)
                    .fontSize(13)
                    .fontColor($r('app.color.text_primary'))
                  Text(log.note)
                    .fontSize(11)
                    .fontColor($r('app.color.text_tertiary'))
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)
                Text(log.result)
                  .fontSize(11)
                  .fontColor($r('app.color.text_secondary'))
              }
              .width('100%')
              .padding(12)
              .borderRadius(10)
              .backgroundColor($r('app.color.bg_surface'))
            }, (log: NetworkAuditLog, index: number) => `${log.id}_${index}`)
          }
        }
        .width('100%')
        .padding({ bottom: 20 })
      }
      .align(Alignment.Top)
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .padding({ left: 20, right: 20 })
  }

  @Builder
  templateSheet() {
    Column() {
      SheetTitleBar({ title: '公文模板中心', onClose: () => this.store.closeSheet() })
      Scroll() {
        Column({ space: 0 }) {
          ForEach(AppConstants.TEMPLATES, (meta: DocTemplateMeta, index: number) => {
            Column() {
            Row({ space: 10 }) {
              Column({ space: 2 }) {
                Row({ space: 6 }) {
                  Text(meta.name)
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('app.color.text_primary'))
                  Text(meta.category)
                    .fontSize(9.5)
                    .fontColor($r('app.color.text_tertiary'))
                    .padding({ left: 4, right: 4, top: 1, bottom: 1 })
                    .borderRadius(4)
                    .backgroundColor($r('app.color.fill_quaternary'))
                  if (meta.proOnly && !this.store.isPro) {
                    Text('Pro')
                      .fontSize(9.5)
                      .fontColor($r('app.color.brand_primary'))
                      .padding({ left: 4, right: 4, top: 1, bottom: 1 })
                      .borderRadius(4)
                      .backgroundColor($r('app.color.brand_soft'))
                  }
                }
                Text(meta.description)
                  .fontSize(11.5)
                  .lineHeight(18)
                  .fontColor($r('app.color.text_tertiary'))
                  .maxLines(2)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
              Image($r('app.media.ic_chevron_right'))
                .width(16)
                .height(16)
                .fillColor($r('app.color.chevron'))
            }
            .width('100%')
            .padding({ left: 14, right: 12, top: 10, bottom: 10 })
            .backgroundColor($r('app.color.bg_surface'))
            .onClick(() => {
              this.store.openDocument(meta.id);
            })
            Row().width('100%').height(0.5).backgroundColor($r('app.color.border_hairline')).margin({ left: 14 })
            }
            .width('100%')
          }, (meta: DocTemplateMeta) => meta.id)
        }
        .width('100%')
        .borderRadius(14)
        .backgroundColor($r('app.color.bg_surface'))
        .border({ width: 0.5, color: $r('app.color.border_hairline') })
        .clip(true)
      }
      .align(Alignment.Top)
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .padding({ left: 20, right: 20 })
  }

  @Builder
  hotwordsSheet() {
    Column() {
      SheetTitleBar({ title: '热词词库', onClose: () => this.store.closeSheet() })
      Column({ space: 10 }) {
        Row({ space: 8 }) {
          TextInput({ text: this.hotWordInput, placeholder: '输入 2-20 字专有名词' })
            .layoutWeight(1)
            .height(42)
            .fontSize(13.5)
            .backgroundColor($r('app.color.bg_surface'))
            .borderRadius(11)
            .border({ width: 0.5, color: $r('app.color.border_hairline') })
            .onChange((value: string) => { this.hotWordInput = value; })
          Button('添加')
            .height(42)
            .padding({ left: 16, right: 16 })
            .fontSize(13)
            .fontColor(Color.White)
            .backgroundColor($r('app.color.brand_primary'))
            .borderRadius(11)
            .onClick(() => {
              this.store.addHotWord(this.hotWordInput).then((ok: boolean) => {
                if (ok) this.hotWordInput = '';
                else promptAction.showToast({ message: '热词无效、重复或已达上限' });
              });
            })
        }
        .width('100%')

        Text(`${this.store.settings.hotWords.length} / ${this.store.isPro ? AppConstants.PRO_HOTWORDS : AppConstants.FREE_HOTWORDS} 条 · 会话热词随离线识别生效`)
          .fontSize(11.5)
          .fontColor($r('app.color.text_tertiary'))
          .width('100%')

        Scroll() {
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(this.store.settings.hotWords, (word: string) => {
              Row({ space: 5 }) {
                Text(word).fontSize(12).fontColor($r('app.color.text_secondary'))
                Image($r('app.media.ic_close')).width(10).height(10).fillColor($r('app.color.text_tertiary'))
              }
              .height(28)
              .padding({ left: 9, right: 8 })
              .borderRadius(8)
              .backgroundColor($r('app.color.fill_quaternary'))
              .margin({ right: 6, bottom: 6 })
              .onClick(() => { this.store.removeHotWord(word); })
            }, (word: string) => word)
          }
          .width('100%')
        }
      .align(Alignment.Top)
        .height(150)
        .scrollBar(BarState.Off)

        Text('行业热词包')
          .fontSize(12)
          .fontColor($r('app.color.text_tertiary'))
          .width('100%')
        Row({ space: 8 }) {
          ForEach(['政务', '法律', '金融'], (name: string, index: number) => {
            Button(name)
              .height(30)
              .padding({ left: 12, right: 12 })
              .fontSize(12)
              .fontColor($r('app.color.brand_primary'))
              .backgroundColor($r('app.color.brand_soft'))
              .borderRadius(15)
              .onClick(() => { this.store.applyHotWordPack(index); })
          }, (name: string) => name)
        }
        .width('100%')
      }
      .width('100%')
      .padding(16)
      .borderRadius(16)
      .backgroundColor($r('app.color.bg_surface'))
      .border({ width: 0.5, color: $r('app.color.border_hairline') })
    }
    .width('100%')
    .height('100%')
    .padding({ left: 20, right: 20 })
  }

  @Builder
  meetingActionsSheet() {
    Column() {
      SheetTitleBar({ title: '会议操作', onClose: () => this.store.closeSheet() })
      Scroll() {
        Column({ space: 0 }) {
          this.actionRow(
            this.confidentialActionTitle(),
            '涉密会议打开时禁止截屏、录屏与多任务预览',
            '', false,
            () => { this.store.toggleConfidential(this.store.meetingActionId); this.store.closeSheet(); }
          )
          Row().width('100%').height(0.5).backgroundColor($r('app.color.border_hairline')).margin({ left: 14 })
          this.actionRow('导出文稿', 'Word / PDF / TXT', '', false, () => {
            this.store.openMeeting(this.store.meetingActionId, false).then(() => {
              this.store.openExport();
            });
          })
          Row().width('100%').height(0.5).backgroundColor($r('app.color.border_hairline')).margin({ left: 14 })
          this.actionRow('删除本场会议', '不可恢复，会同时删除加密音频分片', '', true, () => {
            this.store.pendingDeleteId = this.store.meetingActionId;
            this.store.dialog = 'deleteMeeting';
            this.store.closeSheet();
          })
        }
        .width('100%')
        .borderRadius(14)
        .backgroundColor($r('app.color.bg_surface'))
        .border({ width: 0.5, color: $r('app.color.border_hairline') })
        .clip(true)
      }
      .align(Alignment.Top)
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .padding({ left: 20, right: 20 })
  }

  @Builder
  intentSheet() {
    Column() {
      SheetTitleBar({ title: '小艺意图', onClose: () => this.store.closeSheet() })
      Column({ space: 0 }) {
        this.actionRow('开始会议录音', '等同于说「帮我开始记录会议」', '执行', false, () => {
          this.store.closeSheet();
          this.store.startRecording('');
        })
        Row().width('100%').height(0.5).backgroundColor($r('app.color.border_hairline')).margin({ left: 14 })
        this.actionRow('整理成会议纪要', '生成纪要并打开工作台', '执行', false, () => {
          this.store.closeSheet();
          this.store.setTab(1);
          this.store.openDocument('minutes');
        })
        Row().width('100%').height(0.5).backgroundColor($r('app.color.border_hairline')).margin({ left: 14 })
        this.actionRow('检索预算会议', '在纪要中搜索「预算」', '执行', false, () => {
          this.store.closeSheet();
          this.store.setTab(0);
          this.store.setSearchQuery('预算');
        })
      }
      .width('100%')
      .borderRadius(14)
      .backgroundColor($r('app.color.bg_surface'))
      .border({ width: 0.5, color: $r('app.color.border_hairline') })
      .clip(true)
      Text('系统级 Intents Kit 声明将在上架配置阶段接入；此面板用于验证三条高频意图的落地行为。')
        .fontSize(11.5)
        .lineHeight(18)
        .fontColor($r('app.color.text_tertiary'))
        .padding({ top: 10, left: 4 })
    }
    .width('100%')
    .height('100%')
    .padding({ left: 20, right: 20 })
  }

  @Builder
  editSheet() {
    Column() {
      SheetTitleBar({
        title: this.store.editingKind === 'segment' ? '校对转写' : '编辑文稿',
        onClose: () => this.store.closeSheet()
      })
      Column({ space: 12 }) {
        TextArea({ text: this.store.editingText, placeholder: '输入内容' })
          .layoutWeight(1)
          .fontSize(14.5)
          .lineHeight(23)
          .fontColor($r('app.color.text_primary'))
          .backgroundColor($r('app.color.bg_surface'))
          .borderRadius(12)
          .border({ width: 0.5, color: $r('app.color.border_hairline') })
          .onChange((value: string) => { this.store.editingText = value; })
        PrimaryButton({
          label: '保存修改', onTap: () => {
            this.store.saveBlockEdit(this.store.editingText);
          }
        })
      }
      .width('100%')
      .layoutWeight(1)
      .padding(16)
      .borderRadius(16)
      .backgroundColor($r('app.color.bg_surface'))
      .border({ width: 0.5, color: $r('app.color.border_hairline') })
    }
    .width('100%')
    .height('100%')
    .padding({ left: 20, right: 20 })
  }

  build() {
    Column() {
      if (this.store.sheet === 'security') {
        this.securitySheet()
      } else if (this.store.sheet === 'polish') {
        this.polishSheet()
      } else if (this.store.sheet === 'export') {
        this.exportSheet()
      } else if (this.store.sheet === 'import') {
        this.importSheet()
      } else if (this.store.sheet === 'speaker') {
        this.speakerSheet()
      } else if (this.store.sheet === 'speakerMerge') {
        this.speakerMergeSheet()
      } else if (this.store.sheet === 'membership') {
        this.membershipSheet()
      } else if (this.store.sheet === 'permissions') {
        this.permissionsSheet()
      } else if (this.store.sheet === 'legal') {
        this.legalSheet()
      } else if (this.store.sheet === 'feedback') {
        this.feedbackSheet()
      } else if (this.store.sheet === 'network') {
        this.networkSheet()
      } else if (this.store.sheet === 'templates') {
        this.templateSheet()
      } else if (this.store.sheet === 'hotwords') {
        this.hotwordsSheet()
      } else if (this.store.sheet === 'meetingActions') {
        this.meetingActionsSheet()
      } else if (this.store.sheet === 'intent') {
        this.intentSheet()
      } else if (this.store.sheet === 'blockEdit' || this.store.sheet === 'segmentEdit') {
        this.editSheet()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.bg_canvas'))
  }
}
