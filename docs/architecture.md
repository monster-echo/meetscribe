# 架构与数据流

## 运行时视图

```mermaid
flowchart TB
    UI["ArkUI 三 Tab / 侧栏 / Sheets"] --> Store["AppStore @ObservedV2 唯一状态源"]
    Card["2x2 Form 卡片"] --> Store
    Intent["桌面/意图 menuCode"] --> Ability["EntryAbility"] --> Store
    Store --> Rec["RecordingService"]
    Rec --> Audio["AudioCapturer 16k PCM"]
    Rec --> Asr["Core Speech Kit 离线长语音"]
    Rec --> Vault["AudioVault HUKS AES-256-GCM 10s 分片"]
    Store --> DB["RelationalStore encrypt=true"]
    Store --> Engine["TextAnalyzer + TemplateEngine"]
    Store --> Export["Docx / Pdf / Txt"]
    Store --> Player["AVPlayer WAV 回听"]
    Store --> IAP["IAP Kit 订阅"]
    Store --> Cal["Calendar Kit"]
    Store --> Form["Form Kit 卡片快照"]
    Vault --> DB
    Engine --> DB
```

## 状态原则

1. **唯一事实源**：数据库是持久化事实，Store 是内存事实。页面不缓存会议数据。
2. **写后重读**：任何写库动作完成后重新读取相关表并替换 `@Trace` 数组，保证 V2 观察与重启一致。
3. **失败可恢复**：录音分片先落盘再更新 manifest；ASR 失败不影响音频；导出失败不修改原文。
4. **零网络默认**：只有 IAP 会主动联网；其余服务为纯本地或用户主动发起的系统分享。

## 关键文件

| 文件 | 职责 |
|---|---|
| `entry/src/main/ets/services/AppStore.ets` | 状态、录音编排、公文、导出、会员、恢复、卡片快照 |
| `services/RecordingService.ets` | AudioCapturer、10s 分片、ASR 喂入、后台任务、暂停/继续 |
| `services/OfflineAsrService.ets` | Core Speech Kit 引擎生命周期、1280B 分帧、监听回调 |
| `services/AudioVault.ets` | 加密分片、manifest、恢复扫描、WAV 拼装 |
| `services/MeetingDatabase.ets` | 加密 RDB 表与查询 |
| `services/Engine.ets` | 实体/待办/关键句、7 套模板、脱敏、端侧润色 |
| `services/DocxExporter.ets` | 手写 ZIP + OOXML 公文 |
| `services/PdfExporter.ets` | 手写 PDF 1.4 + 中文 Type0 字体 |
| `components/Workbench.ets` | 声波画布、转写流、公文纸面、双栏 |
| `pages/Index.ets` | Tab/侧栏、Sheet/Dialog 宿主、隐私与引导浮层 |

## 存储布局

```text
filesDir/
├── meetscribe.db                    # 加密 RDB（HUKS 托管）
├── vault/<meetingId>/
│   ├── manifest.json                # 分片数、时长、状态
│   ├── chunk_0000.msc               # MSV1 + nonce + AES-GCM ciphertext
│   └── chunk_0001.msc
├── exports/<title>_<date>.<ext>
└── meetscribe_backup_<ts>.msbak     # HUKS 加密 JSON 备份

cacheDir/
└── meetscribe_<meetingId>.wav       # 回听临时 WAV（可被系统清理）
```

## 崩溃恢复

```mermaid
sequenceDiagram
    participant App
    participant Vault
    participant DB
    App->>Vault: listPending()
    Vault-->>App: manifest.status = recording
    App->>App: 弹「发现未完成的会议录音」
    alt 恢复
        App->>DB: upsert meeting(interrupted)
        App->>Vault: finalize(interrupted)
        App->>App: 打开工作台 / 可回听
    else 丢弃
        App->>Vault: deleteSession
        App->>DB: delete meeting（若仍为 recording）
    end
```
