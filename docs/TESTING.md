# MeetScribe 测试方案：AGC 云测试 × 本地预检 × 自建回归

## 0. 结论先说

**不要二选一，建议三层组合，先把「云端铺机型」和「本地跑核心」分开：**

| 层 | 工具 | 负责 | 频率 | 成本 |
|---|---|---|---|---|
| L1 本地上架预检 | DevEco Testing「应用上架预检」 | 兼容 / 性能 / 稳定性 / UX / 功耗；包不出本地 | 每次提测、发版前 | 免费（需真机/模拟器） |
| L2 云端机型矩阵 | AGC「质量 > 云测试」+「云调试」 | 直板 / 折叠 / 平板的安装、启动、探索、崩溃、性能、UX、隐私 | 每周 / 发版前 | HarmonyOS NEXT 专享机型每天 300 分钟免费额度，超出按 AGC 计费 |
| L3 自建自动化回归 | 1 台 Mac mini + 2~3 台真机 + `hdc` + Hypium / UiTest | 构建、静态检查、单元测试、UI 冒烟、录音/ASR/导出 E2E | 每次提交 / 每晚 | 设备沉没成本 + 约 1~2 小时/周维护 |

**不推荐自建大规模云真机池。** 自建 10 台以上设备的成本、供电、USB 稳定性、系统升级、测试 Agent 维护，远高于 AGC 300 分钟/天的免费额度；但 **录音 → 离线 ASR → 公文 → 导出** 这条核心链路，云测试目前很难替你做，必须本地真机。

> 关键边界：`custom test`（上传自己的自动化脚本）当前只支持 HarmonyOS API < 10；MeetScribe 是 API 12+，所以 **AGC 云测试只能跑平台标准场景（兼容性/稳定性/性能/UX/隐私/探索），不能把我们的 UiTest 脚本传上去跑**。自己的脚本要放在 L3 本地跑。

---

## 1. 各平台能力与边界

### 1.1 AGC 云测试

入口：AppGallery Connect → 我的项目 → 质量 → 云测试 → 创建测试任务。

- 支持 HarmonyOS NEXT API ≥ 10 的应用 / 元服务，HAP/APP 格式。
- 测试范围：兼容性、稳定性、性能、功耗、UX、隐私。
- 线上设备：HarmonyOS NEXT 直屏手机、折叠屏手机、平板；**没有 2in1 / 鸿蒙 PC**，PC 适配要本地测。
- HarmonyOS NEXT 专享机型：每个开发者账号 **每天 300 分钟免费额度**（以 AGC 页面当期为准）。
- 兼容性：自动完成首次安装、再次安装、卸载、启动，检查崩溃、无响应、闪退、黑白屏、无法回退。
- 稳定性：Monkey / 探索式长时间遍历，抓崩溃、ANR、泄漏、异常日志。
- 性能：冷启动、内存、CPU、帧率、流量等。
- UX：大屏/折叠、字体、深色、布局截断等体验问题。
- 隐私：权限申请时机、隐私弹窗、超范围收集等。
- 云调试：远程真机手动操作，适合「某个型号上复现一下」。
- 预置条件 / 预处理：平台可在遍历前同意隐私声明、自动授予定位/通知/网络等权限、跳过引导页。**但录音麦克风、离线 ASR、IAP、日历等仍建议本地/云调试手动确认。**

**能替我们做什么：** 机型适配、安装升级卸载、启动、探索式崩溃、性能基线、隐私合规初筛、没有的折叠/平板机型验证。

**不能替我们做什么：**

- 无法让云端设备「听到」我们播放的会议音频；离线 ASR 准确率、说话人切分、声纹、音频分片恢复都无法在标准云测试里闭环。
- 无法上传 API 12+ 的自定义 UiTest 脚本跑业务断言。
- 没有 2in1，无法验证鸿蒙 PC 键鼠 / 多窗口 / 双栏。
- 无法验证导出后的 Word/PDF 在 WPS/Office 的真实排版（可人工下载报告产物，但设备上未必有 WPS）。

### 1.2 DevEco Testing（本地）

入口：下载 DevEco Testing 客户端 → 连接真机/模拟器 → 测试服务 → 上架预检 / 性能 / 稳定性 / UX / 探索测试。

- 「应用上架预检（本地）」与华为应用市场同规则，**包体不出本地环境**，特别适合密记这种隐私敏感应用。
- 支持 HarmonyOS 5.0 及以上。
- 可配置「跳过预处理」：预处理会授予定位、通知、网络等权限并跳过引导页。
- 探索测试支持指定入口、控件黑名单、场景压测；适合把「录音/完成/导出」这种高风险动作排除或定向压测。

**建议：** 每次发版前先跑本地上架预检，再跑 AGC 云测试。本地预检能提前消掉大部分审核类问题，云测试只补机型广度。

### 1.3 自建 CI（Hypium + UiTest + hdc）

自建只做「确定性回归」，不做大规模机型覆盖：

- 纯函数/引擎单测：`Formatters`、`TextAnalyzer`、`TemplateEngine`、`Desensitizer`、`LocalPolisher`、DOCX/PDF 生成结果。
- UI 冒烟：首次启动 → 隐私同意 → 引导 → 载入示例 → 纪要列表 → 工作台 → 公文成稿 → 导出面板 → 设置。
- 录音链路（真机）：授予麦克风 → 录音 30 秒 → 暂停/继续 → 打点 → 完成 → 检查片段/纪要 → 导出 → 回听。
- 容灾：录音中 `aa force-stop` → 重启 → 恢复弹窗 → 恢复 → 音频可回听。
- 导出产物：`unzip -t` 校验 docx，`pypdf`/阅读器校验 PDF，检查中文字体/水印。

**设备建议（最小集）：**

- 1 台直板旗舰（Pura / Mate 系列）
- 1 台折叠屏（Mate X 系列，能展开/折叠）
- 1 台平板（MatePad）或 1 台 2in1（如果 PC 是重点）
- 1 台旧系统版本设备（HarmonyOS 5.x）用于兼容性下限

Mac mini（macOS）作为 CI Runner，装 DevEco Studio / SDK / hdc；USB Hub 带独立供电；设备常连、关闭自动锁屏、关闭系统更新。

---

## 2. MeetScribe 专项测试矩阵

### 2.1 功能用例（P0）

| 编号 | 场景 | 预期 |
|---|---|---|
| T01 | 首次启动隐私弹窗，拒绝 | 退出应用，不写任何会议数据 |
| T02 | 同意隐私 → 三步引导 → 首页 | 示例数据可加载，锁标可打开端侧安全说明 |
| T03 | 搜索「预算」/ 发言人 | 列表实时过滤；清空恢复 |
| T04 | 全部 / 会议 / 公文筛选 | 分类正确，计数正确 |
| T05 | 打开示例会议 → 工作台 | 转写流、声波、计时、模板 chips 正常 |
| T06 | 录音权限拒绝 | 提示权限说明，已有会议仍可查看 |
| T07 | 录音 30s → 暂停 → 继续 → 完成 | 时长连续、分片连续、生成纪要 |
| T08 | 飞行模式下录音 | 可实时出字；不产生网络请求 |
| T09 | 录音中锁屏/切后台 30s | 录音不中断，回到前台计时连续 |
| T10 | 录音中 `aa force-stop` → 重启 | 出现「发现未完成的会议录音」；恢复后可回听 |
| T11 | 打点 / 取消打点 | 转写卡片红点与文档督办同步 |
| T12 | 发言人重命名 / 合并 | 全局段落更新，S 编号正确 |
| T13 | 实体高亮 | 人名/金额/日期/地点可点击/可读，不只靠颜色 |
| T14 | 待办勾选 / 加入日历 | 勾选状态持久化；拒绝日历权限有降级提示 |
| T15 | 7 套模板切换 | 免费模板可用；Pro 模板弹会员 |
| T16 | 编辑标题/段落 | 自动保存，重进不丢；导出内容同步 |
| T17 | 脱敏润色 | 占位符预览、本地回填、严格离线提示 |
| T18 | 导出 TXT / 带水印 PDF / Word（Pro） | 文件可打开；中文正常；免费版 Word 弹会员 |
| T19 | 系统分享 / 另存 | 分享面板可拉起；取消不崩溃 |
| T20 | 会员购买 / 恢复购买 | 不支持 IAP 的设备给出明确提示，不崩溃 |
| T21 | 热词添加/删除/行业包 | 免费 20 条上限；Pro 包可用 |
| T22 | 抹除全部数据 | 录音/转写/文稿/导出/备份清理；空态可载入示例 |
| T23 | 深色模式 / 2 倍字体 / 分屏 | 不截断，不重叠，色彩对比度可读 |
| T24 | 折叠屏展开/折叠 | 自动单栏/双栏，无重建丢状态 |
| T25 | 涉密会议 | 截屏/录屏/最近任务预览被阻止（视设备策略） |

### 2.2 非功能基线

- 冷启动 ≤ 1.2s（中端机）；录音点击到采集 ≤ 500ms。
- 实时转写延迟 ≤ 800ms（本地安静普通话，内部测试集）。
- 1 小时会议生成纪要 ≤ 30s。
- 列表 60fps 无掉帧；4 小时录音内存峰值 ≤ 350MB。
- 息屏录音 1 小时耗电 ≤ 8%（参考机型，估算）。
- 存储 < 500MB 预警、< 100MB 自动停止并保存。
- 连续录音 4 小时不丢失，崩溃/断电丢失 ≤ 10 秒。

### 2.3 隐私与安全

- 网络活动面板：正常使用 30 天原文出站 0 B；只有 IAP 记录。
- 严格离线模式：飞行模式下全链路可用；无任何出站。
- HUKS：卸载重装后旧备份不可解密（预期）；应用沙箱文件不可读。
- 权限最小化：麦克风、日历均在使用时申请；拒绝后降级。
- 隐私合规：AGC 隐私托管 + 应用内自定义弹窗 **不要出现双弹窗**；如需托管，关闭应用内首启弹窗或改由系统统一弹。

---

## 3. AGC 云测试操作步骤

1. 在 AGC 创建项目与应用，包名 `tech.zhongbei.meetscribe`，与 `AppScope/app.json5` 一致。
2. 用 DevEco Studio 生成 **已签名** 的 release HAP 或 APP（AGC 渠道包）；记录 `versionName/versionCode`。
3. 登录 AGC → 我的项目 → 质量 → 云测试 → 测试任务 → 创建测试任务。
4. 选择测试对象：上传 HAP/APP；选择 HarmonyOS NEXT。
5. 选择测试范围：
   - 第一轮：兼容性 + 稳定性（覆盖安装/启动/崩溃）。
   - 第二轮：性能 + UX（冷启动、内存、折叠/平板布局）。
   - 发版前：隐私 + 兼容性全量。
6. 选择机型：直板 + 折叠 + 平板各 1~2 台；不要一次全选热门机型，避免排队与额度消耗。
7. 预置条件（可选）：如需要登录/特定入口，配置账号或自定义指令；探索测试可依赖平台预处理（同意隐私、授权、跳过引导）。
8. 创建任务，等待报告；重点看：崩溃/ANR 堆栈、黑白屏截图、启动耗时、内存曲线、权限弹窗截图、机型/分辨率/折叠状态。
9. 失败用例在「云调试」里用同型号远程真机复现；云调试适合手动点工作台/设置/导出面板。
10. 报告与日志归档到 `docs/test-reports/`（建议 gitignore，不上传真实会议数据）。

### 云测试前的准备清单

- [ ] release 包已签名，能本地安装启动。
- [ ] 首启隐私弹窗可被「预处理」自动同意；若不能，准备一个测试包（见 3.1）。
- [ ] 首次启动不依赖登录/网络。
- [ ] 示例数据可一键载入，空态不白屏。
- [ ] 权限拒绝路径不崩溃。
- [ ] 应用内无真实会议/个人信息；使用合成示例。
- [ ] 版本号、应用名、图标、隐私政策、ICP 备案信息完整。

### 3.1 关于「测试包」

AGC 标准场景通常会自动处理隐私/权限，但为了确定性回归，建议额外维护一个 **内部测试包**：

- 独立 `buildMode` 或 `product`，用 `buildProfileFields` 写入 `AUTOTEST=true`；
- 启动时自动 `privacyAccepted=true`、`onboardingSeen=true`、载入示例、`strictOffline=true`；
- 不进入正式包（release 包 `AUTOTEST=false`），避免审核与隐私风险；
- 测试包只用于 DevEco Testing / 自建 CI / 云调试手动，不用于 AGC 正式上架测试。

本项目目前**没有**加这个后门；如果后续要接 AGC 自动化，建议按上述方式加，而不是用 `want.parameters` 在正式包里留开关。相关构建配置可参考华为 `buildProfileFields` 文档。

---

## 4. 自建 CI 方案

### 4.1 拓扑

```text
Git push / MR
   ↓
Self-hosted runner (Mac mini)
   ├─ python3 scripts/check_project.py
   ├─ hvigorw assembleHap (debug + release)
   ├─ hdc install -r <signed.hap>
   ├─ hdc shell aa start -a EntryAbility -b tech.zhongbei.meetscribe
   ├─ hdc shell uitest dumpLayout / snapshot_display
   ├─ hdc shell aa test ... (Hypium UI/单元测试)
   ├─ 抓 hilog / crash / 截图 / 报告
   └─ 归档 artifacts，失败阻断合并
```

### 4.2 最小命令

```bash
# 设备
hdc list targets
hdc -t <connectKey> install -r entry/build/default/outputs/default/entry-default-signed.hap
hdc -t <connectKey> shell aa start -a EntryAbility -b tech.zhongbei.meetscribe
hdc -t <connectKey> shell "uitest dumpLayout -p /data/local/tmp/meetscribe.json"
hdc -t <connectKey> shell "snapshot_display -f /data/local/tmp/meetscribe.jpeg"
hdc -t <connectKey> file recv /data/local/tmp/meetscribe.jpeg ./artifacts/
hdc -t <connectKey> shell hilog -x > ./artifacts/hilog.txt
```

仓库里的 `scripts/local-smoke.sh` 已封装「构建 → 安装 → 启动 → dump → 截图 → 拉取」。它不做断言；断言交给 Hypium / UiTest。

### 4.3 Hypium 测试分层

1. **Local Unit（`src/test`）**：纯函数、模板、脱敏、导出字节结构；不依赖设备。
2. **Instrumented Test（`src/ohosTest`）**：启动 Ability、UI 控件断言、权限/弹窗流程；`aa test` 跑。
3. **真机 E2E**：录音/ASR/回听/导出，建议手工或半自动（播放预置音频 + 固定时长），不要强行全自动。

`@ohos.UiTest` 基本写法：

```typescript
import { Driver, ON, BY } from '@ohos.UiTest';

const driver = Driver.create();
await driver.assertComponentExist(ON.text('纪要'));
await driver.waitForIdle(3000, 5000);
// 点击「同不同意」/「载入示例」/「设置」等
```

> API 12+ 的 `custom test` 不能上传到 AGC，但同一套 UiTest 可以在本地 runner 跑；测试代码不要依赖只有云测试才有的接口。

### 4.4 建议的 CI 阶段

| 阶段 | 内容 | 阻断 |
|---|---|---|
| pre-commit | `check_project.py`、格式/静态检查 | 是 |
| per-MR | 构建 debug、Local Unit、UI 冒烟（真机） | 是 |
| nightly | 录音 30s 全链路 + 崩溃恢复 + 导出结构校验 | 是（主干） |
| pre-release | DevEco Testing 上架预检 + AGC 兼容/稳定性 + 真机 4h 录音 | 是 |
| post-release | AGC 云调试抽查、线上崩溃/舆情 | 否 |

---

## 5. 录音/ASR 的测试策略（关键）

云测试无法「对着麦克风说话」，所以：

1. **本地真机 + 外部播放**：用另一台设备播放 10~30 分钟合成会议音频（含 2~3 个说话人、金额/日期/待办句），手机飞行模式录音；检查实时出字、说话人切分、实体、待办、纪要、导出。
2. **测试夹具（推荐补）**：增加 `RawFileAudioFeeder`，从 `resources/rawfile/test/meeting_16k_mono.wav` 读取 PCM，按 1280B / 40ms 喂给 `OfflineAsrService`，绕过麦克风。这样可以在 CI/模拟器上稳定回归转写→纪要→导出。
3. **纯引擎单测**：不跑 ASR，直接用固定 `TranscriptSegment[]` 测 `TextAnalyzer`、`TemplateEngine`、`DocxExporter`、`PdfExporter`。这能覆盖 80% 的确定性逻辑，且不依赖设备。
4. **ASR 质量**：单独维护 10~20 条合成/授权音频，人工标注字准率；不要用真实涉密会议。

> 如果要把「测试夹具」做进项目，建议只在 debug/test 构建启用，正式包不包含 rawfile 测试音频，避免包体与隐私问题。

---

## 6. 成本与决策

- AGC：HarmonyOS NEXT 专享机型每天 300 分钟免费；一次兼容性多机型并行会按设备消耗时长，先小批量跑。超出按 AGC 当期计费。
- DevEco Testing：本地免费；需要一台能连真机的 Mac/Windows。
- 自建：Mac mini + 2~3 台设备是一次性投入；维护主要是系统升级、USB 断连、测试脚本。**不建议自建 10 台以上设备池。**
- 推荐顺序：
  1. 本周：DevEco Testing 本地预检 + 1 轮 AGC 兼容性（直板/折叠/平板各 1）。
  2. 下周：补 Hypium 纯引擎单测 + 本地 UI 冒烟；把 `scripts/local-smoke.sh` 接入 self-hosted runner。
  3. 发版前：AGC 兼容性 + 稳定性 + 隐私；本地 4 小时录音 + 崩溃恢复 + DOCX/PDF 人工验收。
  4. 有预算再考虑第二台折叠/平板；不要先买一堆设备。

---

## 7. 参考

- [AGC 云测试业务介绍](https://developer.huawei.com/consumer/cn/doc/doccenter-testing/agc-help-cloudtest-introduction-0000002255036400)
- [AGC 云测试 FAQ](https://developer.huawei.com/consumer/cn/doc/app/agc-help-cloudtest-faq-0000002255036920)
- [DevEco Testing 上架预检](https://developer.huawei.com/consumer/cn/doc/doccenter-testing/publish-testing)
- [自定义测试（API < 10 限制）](https://developer.huawei.com/consumer/cn/doc/appgallery-connect-Guides/agc-cloudtest-customizetest-0000002154022041)
- [获取自定义编译参数 buildProfileFields](https://developer.huawei.com/consumer/cn/doc/doccenter-deveco-studio/ide-hvigor-get-build-profile-para-guide)
- [HarmonyOS UiTest API](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/js-apis-uitest)
