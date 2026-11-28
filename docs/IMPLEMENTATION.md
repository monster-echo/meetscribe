# MeetScribe 实现说明

本文把 `需求与设计文档.md` 的功能项落到代码，并说明 V1.0 的工程取舍。产品视觉以 `prototype.html` 为准，应用内 Token、间距、组件与原型一一对应。

## 1. 分层

```text
UI（pages / components）
  ↓ 只读 @Trace、只调 Store 方法
AppStore（services/AppStore.ets）——唯一状态源与业务编排
  ↓
领域服务
  ├─ RecordingService + OfflineAsrService + AudioVault  录音 / 转写 / 加密分片
  ├─ MeetingDatabase                                   加密 RDB
  ├─ TextAnalyzer + TemplateEngine                     实体、待办、关键句、公文
  ├─ Desensitizer + LocalPolisher                      脱敏与端侧润色
  ├─ DocxExporter / PdfExporter / ExportService        导出与分享
  ├─ PlaybackService                                   WAV 回听
  ├─ IapService / CalendarService / BackupService      会员、日历、备份
  └─ DemoData                                          首启示例
系统 Kit：Audio Kit、Core Speech Kit、HUKS、RelationalStore、AVPlayer、IAP、
          Calendar、Share Kit、Form Kit、Background Tasks
```

所有页面写入后由 Store 重新读库并整体替换数组，规避 ArkTS V2 对深层对象观察的限制；`@Trace` 字段替换即触发重绘。

## 2. 功能映射

| 设计 ID | 状态 | 代码位置 / 说明 |
|---|---|---|
| F01 离线实时转写 | ✅ | `OfflineAsrService`：`online:1`、`recognizerMode:'long'`、1280B 分帧、`writeAudio`；飞行模式可用 |
| F02 录音可靠性 | ✅ | `RecordingService` 每 10s / 320KB 落片；`AudioVault.manifest.json`；启动 `AudioVault.listPending()` 弹恢复 |
| F03 说话人 | ◐ | `TurnDiarizer` 停顿/能量轮次切分（2 人）；重命名、合并完整；声纹模型 V1.1 |
| F04 实体与待办 | ✅ | `TextAnalyzer`：6 类实体、指令句待办、负责人/截止时间；日历写入 `CalendarService` |
| F05 公文模板 | ✅ | `TemplateEngine` 7 套：minutes / notice / outline / visit / record / weekly / report |
| F06 编辑与回听 | ✅ | 点击段落跳音频；`PlaybackService` 0.5–2x；段落长按校对；自动保存 |
| F07 导出 | ✅ | 手写 ZIP + OOXML `.docx`；`PdfExporter` 生成 A4 PDF（免费版带端侧水印）；TXT；系统分享 / DocumentViewPicker 另存 |
| F08 加密存储 | ◐ | 加密 RDB + HUKS AES-256-GCM 分片 + 涉密窗口防截屏；生物识别应用锁 V1.1 |
| F09 实况窗 | ◐ | 应用内状态栏胶囊（时长/状态/最新句）；系统 Live View Kit 需 AGC 权益后接入 |
| F10 服务卡片 | ✅ | 2x2 一键录音卡片；Store 通过 `formProvider.updateForm` 推送快照 |
| F11 小艺意图 | ◐ | 应用内「小艺意图」面板三条高频动作；系统 Intents Kit 声明待上架配置 |
| F12 会员订阅 | ✅ | IAP 自动续期、恢复购买、Pro 门禁；价格从商店拉取，失败回退本地占位 |
| F13 双栏 | ✅ | md/lg/xl 侧栏 + 工作台 46/54 双栏；手机 Segment 切换 |
| F15 热词 | ✅ | 会话热词 `sessionGeneralLexicon`；行业包；免费 20 / Pro 500 |
| F17 搜索 | ✅ | SQL LIKE 联查标题/转写/发言人；分类筛选 |
| F16 导入音频 | ◐ | 入口已收敛为 V1.1 说明；避免给出不可用的转写承诺 |

图例：✅ 完整；◐ 有可用实现但存在已知系统/模型边界。

## 3. 数据模型

`common/Types.ets` 与设计文档 6.4 对齐：

- `MeetingRecord`：状态、级别、时长、说话人数、音频分片、模板、涉密、示例标记；
- `TranscriptSegment`：说话人、起止毫秒、文本、打点类型、波形位置；
- `SpeakerProfile` / `ExtractedEntity` / `ActionItem`；
- `GeneratedDocument` + `DocBlock`：标题、元数据、段落、标题层级、待办、落款、溯源锚点；
- `NetworkAuditLog`、`AudioManifest`、`AppSettings`。

RDB 表：`meetings / segments / speakers / todos / entities / documents / audit_logs`，开启 `encrypt: true` 与 S2 安全等级。

## 4. 录音与 ASR 时序

```text
startRecording
  ├─ 申请 MICROPHONE
  ├─ 创建 meeting + 2 个发言人占位
  ├─ RecordingService.start
  │    ├─ AudioVault.createSession(manifest)
  │    ├─ startBackgroundRunning(AUDIO_RECORDING)
  │    ├─ OfflineAsrService.start（长语音、热词）
  │    └─ AudioCapturer.readData
  │         ├─ 累积 320KB / 10s → HUKS 加密分片
  │         ├─ 累积 1280B → asr.writeAudio
  │         └─ 能量统计 → 句末切分说话人
  ├─ onResult(isFinal) → 写 segments 表 → UI 实时上屏
  └─ 完成
       ├─ flush 尾片、asr.finish、等待 onComplete
       ├─ 文本分析：entities + todos
       ├─ TemplateEngine 生成 minutes
       └─ 更新 meeting.ready、额度、卡片快照
```

## 5. 导出细节

### DOCX

不依赖压缩库，手写 store 模式 ZIP（CRC32、UTF-8 文件名）。`word/document.xml`：

- A4（11906×16838 twips），页边距上 37mm / 下 35mm / 左 28mm / 右 26mm；
- 标题方正小标宋 22pt（`w:sz=44`），正文仿宋_GB2312 三号 16pt（`w:sz=32`）；
- 固定行距 28pt（`w:line=560`），首行缩进 2 字符（`w:firstLine=640`）；
- 红头通知含红色分隔线；待办使用 `□ / ☑`；落款右对齐。

### PDF

手写 PDF 1.4，A4，Type0 `/STSong-Light` + `/UniGB-UCS2-H`，文本以 UTF-16BE 十六进制写入内容流；分页、页脚页码、红头线、右对齐落款均由 `PdfBuilder` 计算。不内嵌 CJK 字体，阅读器使用本机宋体。

### TXT

纪要正文 + 带时间轴的转写原文，便于粘贴进任何系统。

## 6. 隐私与安全

- HUKS 生成不可导出的 AES-256 主密钥；每片随机 nonce，AAD 固定域分隔。
- HUKS 在极少数不支持的模拟器上会失败：该分片退化为明文 `.pcm` 并由每片 `MSV1` 文件头判断，播放仍可用；manifest 的 `encrypted` 仅用于展示。
- 涉密会议打开时 `window.setWindowPrivacyMode(true)`，禁止截屏/录屏/最近任务预览。
- 无广告、统计、崩溃 SDK。网络审计仅记录 IAP 场景。
- 本地备份为 HUKS 加密的会议、转写、待办、实体与文稿 JSON，不含音频分片；换机/重装后旧密钥不可恢复。
- 严格离线模式阻止所有可选云端调用；当前版本润色本来就是端侧，因此开关主要作为可验证承诺与企业策略预留。

## 7. 验证脚本

```bash
python3 scripts/check_project.py
```

检查：JSON/JSON5 可解析、资源引用存在、本地 import 可解析、花括号平衡、Store 成员引用存在、关键文件齐全。它不能替代 DevEco 编译，但能在无 SDK 环境下发现大部分低级错误。

## 8. 后续路线

1. **V1.1**：MindSpore Lite 声纹聚类、音频导入与后台转写、系统 Live View Kit、Intents Kit 声明、生物识别应用锁、Diff 云端润色（显式授权 + 脱敏 + 服务端验签）。
2. **上架配置**：AGC 应用与 IAP 商品、隐私政策托管、应用市场截图/宣传素材、隐私合规检测。
3. **V2.0**：E2EE 多端同步、跨端接续、周报汇总、企业策略与审计。
