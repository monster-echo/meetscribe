# 密记 MeetScribe

> 敏感内容不出设备的 HarmonyOS NEXT 会议转写与公文写作助手。

密记把「会议录音 → 离线转写 → 说话人与待办 → 规范公文 → Word/PDF 导出」整条链路留在设备内：Core Speech Kit 离线识别、HUKS + AES-256-GCM 加密分片、加密关系库、端侧模板排版，默认零网络请求（仅 IAP 订阅核验除外）。

本项目是 [需求与设计文档](./需求与设计文档.md) 与 [`MeetScribe/prototype.html`](./prototype.html) 的 HarmonyOS 原生实现，工程结构与已上架的 **PrismPlayer（棱镜播放器）** 保持一致：单 HAP、Stage 模型、ArkTS + ArkUI 声明式、一套代码适配手机 / 折叠屏 / 平板 / 鸿蒙 PC。

---

## 已实现

| 模块 | 能力 |
|---|---|
| 录音 | AudioCapturer 16kHz/16bit/单声道；暂停/续录；录音长时任务；来电/切后台不中断 |
| 容灾 | 每 10 秒加密分片落盘、manifest 索引、重启检测未完成录音并一键恢复 |
| 离线转写 | Core Speech Kit 长语音离线引擎；1280 字节分帧喂入；部分/最终结果实时上屏 |
| 说话人 | 基于停顿与能量的轮次切分；重命名、合并；S1/S2 编号不依赖颜色 |
| 端侧分析 | 人名/机构/日期/金额/地点/电话实体高亮；督办事项抽取；关键句排序 |
| 公文 | 7 套模板：会议纪要、红头通知、讲话提纲、拜访纪要、谈话笔录、周报、报告 |
| 编辑 | 纪要段落/标题点按编辑；转写长按校对；点击时间戳回跳原声；0.5–2x 回听 |
| 脱敏润色 | 实体占位预览、本地回填、端侧公文用语规范化；严格离线模式 |
| 导出 | 手写 OOXML `.docx`（GB/T 9704 关键版式）、PDF（A4/中文字体，免费版带端侧水印）、TXT；系统分享/另存 |
| 隐私 | 加密 RDB、HUKS 音频分片、涉密会议防截屏窗口、网络活动面板、一键抹除 |
| 多端 | sm 底部三 Tab；md/lg/xl 侧栏 + 工作台双栏对照 |
| 系统入口 | 2x2 一键录音服务卡片；桌面卡片状态推送；首页小艺意图演示入口 |
| 会员 | IAP Kit 自动续期订阅、恢复购买、到期不删数据、免费额度与模板门禁 |

## 工程结构

```text
MeetScribe/
├── AppScope/                       # 应用级配置、分层图标
├── entry/
│   └── src/main/
│       ├── ets/
│       │   ├── entryability/       # 首帧主题、窗口断点、外部唤起
│       │   ├── entryformability/   # 2x2 卡片数据
│       │   ├── entrybackupability/
│       │   ├── widget/pages/       # 桌面卡片 UI
│       │   ├── pages/Index.ets     # 三 Tab / 侧栏 / 弹层宿主
│       │   ├── components/         # 纪要、工作台、设置、Sheets、合规弹窗
│       │   ├── services/           # 录音、ASR、加密、数据库、模板、导出、IAP
│       │   └── common/             # 类型、Tokens、断点、格式化、Markdown
│       ├── resources/              # 浅/深色 Token、SVG 图标、法律文本
│       └── module.json5
├── docs/IMPLEMENTATION.md          # 设计映射、数据流、验收与后续
├── docs/architecture.md
├── prototype.html                  # 交互原型（可直接浏览器打开）
├── 需求与设计文档.md
└── scripts/check_project.py        # 静态自检
```

## 测试

完整方案见 [docs/TESTING.md](./docs/TESTING.md)：AGC 云测试 + DevEco Testing 本地上架预检 + 自建 Mac mini/Hypium 回归三层组合。

```bash
python3 scripts/check_project.py          # 静态自检
./scripts/build-debug.sh debug            # 未签名 HAP
./scripts/local-smoke.sh <signed.hap>     # 安装/启动/dump/截图
```

> AGC 云测试支持 HarmonyOS NEXT API ≥ 10，HarmonyOS NEXT 专享机型每天 300 分钟免费额度；但 `custom test` 自定义脚本仅支持 API < 10，核心录音/ASR 链路仍需本地真机或自建夹具。

## 构建

> 本机已用 DevEco Studio 6.1.1.280 + HarmonyOS 6.1.1 SDK 验证：`BUILD SUCCESSFUL`，产物 `entry/build/default/outputs/default/entry-default-unsigned.hap`（1.6 MB，未签名）。

1. 安装 **DevEco Studio**（推荐 6.1.1+；工程 targetSdk / compatibleSdk 均为 `5.0.0(12)`，已用 HarmonyOS 6.1.1 SDK / API 24 验证构建）。
2. `File → Open` 打开 `MeetScribe` 目录，等待 ohpm 同步。
3. 在 `Project Structure → Signing Configs` 配置调试签名。
4. 连接真机/模拟器，运行 `entry`。

命令行等价：

```bash
./scripts/build-debug.sh debug
# 或手动：
# export DEVECO_SDK_HOME="/Applications/DevEco-Studio.app/Contents/sdk"
# hvigorw --mode module -p module=entry@default -p product=default -p buildMode=debug assembleHap --no-daemon
```

> 本仓库不包含签名材料。上架前需在 AppGallery Connect 创建应用、配置签名与 IAP 商品：
> `meetscribe_pro_monthly`、`meetscribe_pro_yearly`（自动续期订阅）。未配置时应用会展示本地占位价格，并给出「内购服务暂不可用」提示。

## 权限

| 权限 | 申请时机 | 用途 |
|---|---|---|
| `ohos.permission.MICROPHONE` | 首次点「开始录音」 | 采集会议音频并端侧转写 |
| `ohos.permission.KEEP_BACKGROUND_RUNNING` | 录音启动 | 锁屏/切后台不中断 |
| `ohos.permission.READ_CALENDAR` / `WRITE_CALENDAR` | 点待办「加入日历」 | 写入督办提醒 |
| `ohos.permission.INTERNET` | 仅 IAP | 订阅查询、支付与恢复 |

## 隐私

- 默认不发起任何网络请求；应用内「网络活动面板」可查看审计记录。
- 音频与文本使用 HUKS 托管密钥加密，密钥不可导出。
- 首次启动弹出隐私提示，协议全文随包内置，不跳浏览器。
- 支持一键抹除全部本地数据；会员到期不删任何历史数据。
- 「导出本地备份」为 HUKS 加密的记录与文稿归档（不含音频分片），仅能在同一设备的应用密钥下解密。

## 已知边界（V1.0）

MVP 优先跑通「录音 → 转写 → 公文 → 导出」，以下能力留待后续版本或上架配置：

- **说话人声纹聚类**：当前为停顿 + 能量轮次切分（2 人），支持手动重命名/合并；ECAPA-TDNN + NPU 声纹模型在 V1.1。
- **导入音视频转写**：V1.1；当前导入入口会说明限制。
- **云端大模型润色**：未接入任何云端；「脱敏润色」全部在端侧完成。严格离线模式默认物理阻断可选联网。
- **Live View Kit / Intents Kit 系统级声明**：应用内已实现胶囊与意图入口；系统卡片式实况窗与 Insight Intent 需要在 AGC 开通权益并补充 `insight_intent.json`。
- **应用锁/生物识别**：涉密会议已启用窗口隐私模式（禁止截屏/录屏/多任务预览）；生物识别应用锁在 V1.1。

## 验收建议

- 飞行模式：录音、实时出字、生成纪要、导出 TXT/PDF 全链路可用（Word 为 Pro）。
- 录音中锁屏/切后台 30 秒再回来：计时连续，音频分片连续。
- 录音中强杀进程后重启：出现「发现未完成的会议录音」，恢复后音频可回听。
- 深色模式、折叠屏展开/折叠：布局无截断，双栏自动切换。
- 涉密会议：系统截屏应失败或黑屏（取决于设备策略）。
- 免费版导出 Word 应弹出会员引导；PDF 带端侧水印；TXT 可用。

---

设计文档：[需求与设计文档](./需求与设计文档.md) · 交互原型：[prototype.html](./prototype.html) · 实现说明：[docs/IMPLEMENTATION.md](./docs/IMPLEMENTATION.md) · 测试方案：[docs/TESTING.md](./docs/TESTING.md)
