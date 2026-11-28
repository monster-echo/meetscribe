# MeetScribe 工程记忆

适用 `MeetScribe`（`tech.zhongbei.meetscribe`）。只记代码里看不出来、下次会再踩的经验。

## 构建 / 装机 / 截图

```bash
# DevEco 内构建；命令行等价（本机 SDK 路径按实际替换）
export DEVECO_SDK_HOME="/Applications/DevEco-Studio.app/Contents/sdk"
export PATH="$DEVECO_SDK_HOME/default/openharmony/toolchains:$PATH"
hvigorw --mode module -p module=entry@default -p product=default -p buildMode=debug assembleHap --no-daemon
```

- **真机**未签名 HAP 不可直装，验收用 DevEco 调试/发布签名；**HarmonyOS 6.0.1 phone 模拟器**实测可 `hdc install -r` 直装未签名 HAP。
- 模拟器 HDC 地址按本机实际（参考 PrismPlayer：平板 `127.0.0.1:5561`，手机 `127.0.0.1:5555`）。
- `uitest dumpLayout -p /data/local/tmp/l.json` 的 `bounds` 是物理 px；密度 2 时 ÷2=vp。
- 截图：`snapshot_display -f /data/local/tmp/x.jpeg`（后缀必须 `.jpeg`）。

## 已验证环境 / 构建

- 本机：DevEco Studio **6.1.1.280**，HarmonyOS **6.1.1 SDK / API 24**。
- `build-profile.json5` 的 `targetSdkVersion` / `compatibleSdkVersion` 均为 `5.0.0(12)`；`oh-package.json5` / `hvigor-config.json5` 的 `modelVersion` 为 `5.0.0`（与 DevEco 6.1.1 模板一致，不要写 26.0.0）。
- `./scripts/build-debug.sh debug` 已 **BUILD SUCCESSFUL**，产物约 1.6 MB 未签名 HAP。
- 模拟器 `HarmonyOS 6.0.1(21) phone` 可直装未签名 HAP：`hdc install -r ...`；真机/上架仍需 AGC 调试或发布签名。
- 启动/隐私/引导/示例/工作台/公文/设置/深色/录音权限/分片恢复已在模拟器手工跑通；ASR 在模拟器无麦克风输入，只验证了录音与恢复链路。

## UI 踩坑（本工程实测）

- `Scroll` 内容高度小于视口时默认 **垂直居中**，必须 `.align(Alignment.Top)`；纪要列表、设置、公文纸面、所有 Sheet 都已加。
- `@Builder` 方法传 `isOn`/回调时，参数刷新可能滞后：设置页开关不要用 `@Builder toggleRow(isOn, onChange)`，改用独立 `SettingToggleRow` 组件 + `SwitchPill` 自定义开关。原生 `Toggle` 会在主题切换时先 `onChange(true)` 再 `onChange(false)`，导致深色模式闪回。
- `Stack` 没有 `.justifyContent()`，用 `.alignContent(Alignment.Center)`。
- 自定义组件 `@Param size` 会撞 `CustomComponent.size`，改名 `diameter`。

## 本工程结构

- **单 HAP**：`entry` 内含 pages / components / services / common；不拆 HSP/HAR，减少多模块签名与依赖成本（与 PrismPlayer 一致）。
- **状态**：`AppStore` 是唯一 `@ObservedV2`；页面全部 `@ComponentV2` + `@Param store`。写库后必须重读并整体替换数组，直接改嵌套字段不会触发 V2 观察。
- **设置**：`persistSettings()` 会 `cloneSettings()` 后整体替换，否则 Toggle/主题不会刷新。
- **布局**：`Layout` 断点 sm<600 / md<840 / lg<1440；`md` 侧栏收成图标轨，工作台 46/54 双栏。

## 录音 / ASR 坑

- `speechRecognizer.writeAudio()` 每次**只能 640 或 1280 字节**，间隔 20/40ms；必须 `setListener` → `startListening` 后再写。我们统一用 1280B。
- `online: 1` 才是离线（当前只有离线）；`recognizerMode: 'long'`；`maxAudioDuration` 最大 8h。
- `onResult` 的 `isFinal` 才是完整句；`isLast` 不要当句子结束用。
- AudioCapturer 的 `readData` 回调块大小不保证等于 1280；必须先累积再切帧。
- 暂停用 `capturer.stop()`，继续用 `start()`；关闭回调要在 release 前 `off('readData')`。
- 录音长时任务：`module.json5` 的 `backgroundModes: ["audioRecording"]` + `startBackgroundRunning(AUDIO_RECORDING)`；`wantAgent.WantAgentInfo` 用的是 `operationType`，不是 `actionType`。
- 分片每 10s 或 320KB 落盘；manifest 在 `filesDir/vault/<id>/manifest.json`。启动时 `AudioVault.listPending()` 只认 `status === 'recording'`。
- HUKS 对 320KB 一次性 `finishSession` 在极少数模拟器会失败：失败时写明文 `.pcm` 兜底，靠每片 `MSV1` 头判断真实格式；不要用 manifest.encrypted 判断单片。

## 数据 / 导出坑

- RDB 必须 `encrypt: true` + S2；卸载重装/清数据后密钥变化，旧备份无法解密，这是预期。
- 手写 DOCX 时 ZIP 用 store 模式；文件名 UTF-8 flag `0x0800`；CRC32 必须是无符号。
- DOCX 的 `w:pPr` 子元素顺序：`spacing → ind → jc`；`w:rPr` 只放 run 内，别塞进 pPr。
- PDF 用 `/STSong-Light` + `/UniGB-UCS2-H`，文本 UTF-16BE hex；不要加 `/W` 覆盖 CJK 宽度，否则字距会挤。
- `systemShare.SharedRecord` 的 docx UTD 是 `org.openxmlformats.wordprocessingml.document`，PDF 是 `com.adobe.pdf`，TXT 是 `general.plain-text`。
- `DocumentViewPicker.save()` 的 `newFileNames` 是文件名数组；保存到 URI 用 `fs.openSync(uri, ...)`。

## 服务卡片

- 卡片进程只读 `preferences` 的 `card_snapshot`，不碰 RDB；主进程 `AppStore.writeCardSnapshot()` 落快照后 `formProvider.updateForm` 推送。
- 卡片 `postCardAction` 传 `menuCode: 'start_record'`；EntryAbility 只暂存为 `LaunchAction`，等隐私同意 + Store 初始化后执行，避免首启直接申请麦克风。
- `form_config.json` 的 `src` 相对模块根；卡片尺寸只声明 2*2。

## UI 约定

- 图标一律用 `entry/src/main/resources/base/media/ic_*.svg` + `.fillColor()`；chevron 固定 16×16vp，不用 SymbolGlyph（评审按实际占位算）。
- 上架审核要求：隐私弹窗「同意」独立可点、协议全文内置可读；会员页必须有「恢复购买」与《会员服务协议》。
- 录音中全程静音，不播放提示音；仅启动时一次短震（V1.1 补）。
- 涉密会议打开时 `ThemeManager.setPrivacyMode(true)`；切出工作台记得复位。

## 静态自检

```bash
python3 scripts/check_project.py
```

无 SDK 环境下至少保证：JSON/JSON5 可解析、资源引用存在、本地 import 可解析、花括号平衡、Store 成员引用存在。
