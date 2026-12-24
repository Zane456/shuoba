# Voice Brother - 项目指南

> macOS 原生语音输入应用。Swift + SwiftUI + MLX，按住说话，松开输入。

## 需求与架构

早期内部规格 `PROJECT.md` 已在开源时移除（commit `e2cd1cc`），不再存在。现在的真相来源 = **代码本身** + 本文件下方各表（平台约束 / 开发原则 / 修改影响范围）+ `README.md` 的功能清单。

## 平台与约束

这是 **macOS 14+** 应用，不是 iOS。所有技术选型必须面向 macOS：
- **不能用 App Sandbox** — CGEventTap 与沙盒不兼容
- **录音浮窗必须用 NSPanel** — SwiftUI Window 无法实现 `NSFloatingWindowLevel` + 点击穿透 + 不抢焦点
- **Qwen3ASRModel 不是线程安全的** — VoiceService 和 MeetingService 各创建独立模型实例
- **CGEventTap 回调必须快速返回** — 重操作派发到后台线程，回调中只设标志位

## 开发原则

### 前后端解耦
前端只依赖 `Shared/` 层的协议和类型，不依赖后端具体实现。前端可用 Mock 独立开发，后端可用单元测试独立验证。两边通过 `@EnvironmentObject` + `@Published` 通信。

### 视觉风格
「天色」（2026-12-23）。全窗口顶部是随真实时间变化的天空（`SkyPalette` 配色 + `SkyView` 绘制），首页内容在地平线下，其他页升起盖住天空、留 98pt。标题 / 分组名用宋体 `Font.vbSong`，正文系统字体。报错用红，不用绿。
- 显示名「说吧」只来自 `zh-Hans.lproj/InfoPlist.strings`。文件名、bundle id、`CFBundleDisplayName` 不许改：权限绑在上面，且访达只在它与文件名一致时才用本地化名。
- 根视图不能加 `.fontDesign`，会盖掉宋体。
- 深浅只由时间决定（`theme.isDark` = `sky.hasLightInk`，约 17:00 到 5:50 为深），**不跟随系统外观**（用户要求）。
- 天空上的文字用 `theme.sky.ink` / `ridgeInk`，不用 `textPrimary`。
- 月亮不加光晕（用户否决）。
- `SkyView` 只在窗口活动、录音或脉冲时动，其余暂停省电。
- 文案：书面、简短、不口语；一屏只留用户要操作的，其余放 `MoreSettings`。侧栏名统一两个字。
- 按钮用 `PressStyle`，别用 `.plain`。白字按钮的底色用 `theme.accentFill`，深色模式的 `accent` 太浅。
- 内容列用 `.pageColumn()`（最宽 680，居中），首页天空高度随窗口走 `SkyView.height(inWindow:)`。
- **切页动画只能写成 GeometryReader 里的 `.animation(_:value:)`，不许用 `withAnimation`**：后者会连窗口尺寸一起动画，此时改窗口大小会让 AppKit 布局死循环崩溃（压力测试必现）。
- 改配色要保对比度：正文 4.5。天空的墨色在约 5.85 和 17.0 点深浅翻转，两侧关键帧故意靠得很近。

### 菜单栏（2026-12-23）
- 菜单只建一次，状态变化原地改标题，打开着也会更新。别改回每次重建。
- `menu.autoenablesItems = false` 不能删，否则灰掉的项照样能点，录音准备中会被误取消。
- 不放最近听写（用户否决）。
- 菜单跟随系统外观，不用 `ThemeManager` 的颜色。

### 从 Python 版翻译（已完成，历史信息）
核心逻辑当初从 Voice Aura Python 版翻译而来。**Python 源码目录 `~/IDE project/Voice-Aura/` 已删除**，翻译已全部落地到 Swift 代码，无需再回看。

## Skill 路由

早期路由的 `macos-hig-designer` / `liquid-glass` / `ui-ux-pro-max` / `minimax-skills:ios-application-dev` **已全部卸载，不复存在**（2026-06-10 harness 体检确认），不要再尝试调用。现行做法：
- 写 SwiftUI 视图 → 用 `Frontend/Components/SettingsUI.swift` 的现成件（SettingsPage / SettingsGroup / SettingsRow / ToggleRow / MoreSettings…）拼，别再手写卡片
- 做录音浮窗 → 参数见 `RecordingOverlayPanel.swift`
- UI 设计评审需要时 → `ui-ux-pro-max` 等可重新安装后再路由，安装前别引用

## MCP / 工具路由

| 需要做的事 | 用什么 |
|-----------|-------|
| 查 speech-swift 库的最新 API 或 issue | `zread`（读 GitHub 仓库）或 `gh` CLI |
| 查 Apple 文档 / SwiftUI API | `tavily_search` → `tavily_extract` 读全文 |
| 搜索 macOS 开发最佳实践 | `tavily_search` 或 `web-search-prime` |
| 读任意网页内容 | `tavily_extract`（最完整）→ `web-reader`（快速） |
| 理解开源项目结构/代码 | `zread`（get_repo_structure / read_file / search_doc） |
| 分析截图 / UI 设计稿 / 技术图表 | `zai-mcp-server`（analyze_image / ui_diff_check 等） |
| 跨会话搜索历史上下文 | `sess` skill（cc-memory；`claude-mem` MCP 已不存在） |

## 开发阶段

```
Phase 1a: 共享层（协议冻结）     ← 必须最先完成
Phase 1b: 后端核心               ← 1a 完成后开始
Phase 2:  设置界面（可与 1b 并行）← 用 Mock 独立开发
Phase 3:  会议纪要               ← 需要 1b 稳定
Phase 4:  增强功能               ← 菜单栏、录音历史等
```

## 修改影响范围（改之前必读）

修改任何文件前，先查此表确认影响范围。**改共享组件必须验证所有消费方仍正常工作。**

### 共享组件 → 消费方

| 共享组件 | 位置 | 被谁使用 | 改了会影响什么 |
|---------|------|---------|--------------|
| **RecordingOverlayPanel** (singleton) | `Frontend/Components/RecordingOverlayPanel.swift` | 后端经 `Shared/OverlayPresenting.swift` 协议注入（两 facade + 协作者共 23 处调用；仅两 facade init 默认值引用 `.shared`） | 改外观/动画 → 语音和会议的浮窗都变；改 API 签名 → 同步改 OverlayPresenting 协议 + 便捷重载的默认值 |
| **RecordingWaveformView** | `Frontend/Components/RecordingWaveformView.swift` | RecordingOverlayPanel（嵌入） | 改波形 → 语音和会议录音时的浮窗动画都变 |
| **SkyPalette / SkyView** | `Shared/` / `Frontend/Components/` | 主窗口、浮窗、ThemeManager | 改配色 → 全天各时段都要看 |
| **SettingsUI** | `Frontend/Components/SettingsUI.swift` | 全部页面 | 字号、行、分组、输入框样式全在这；改一处五页都变 |
| **ColorExtension + glassCard** | `Frontend/Components/ColorExtension.swift` | 全部页面 | 改卡片 → 全部页面 |
| **RecordRow / ModelOptionRow / LLMSwitchRows** | `Frontend/Components/` | 首页+历史 / 语音+引导 / 语音+录制 | 两页同时变 |
| **TextProcessor** | `Backend/Voice/TextProcessor.swift` | VoiceService、MeetingService | 改语气词过滤 → 两个服务的转写结果都变；注意：会议只用 `removeFillers`，不用替换规则 |
| **ConfigManager** | `Backend/Services/ConfigManager.swift` | 所有 Tab 页 + VoiceService + MeetingService | 改配置项/持久化逻辑 → 全局影响 |
| **Protocols.swift** | `Shared/Protocols.swift` | 所有 Service + 所有用 @EnvironmentObject 的 View | 改协议 = 改合同，前后端都要同步 |
| **Types.swift** | `Shared/Types.swift` | 全局 | 改枚举/结构体 → 所有引用方都要适配 |

### 跨服务耦合（已收敛到 Protocol，2026-07-03 重构）

原 `voiceService?.keyboardListenerRef?.isMeetingActive` 穿透已消除：MeetingService 一律走 `voiceService?.setMeetingActive(_:)`（VoiceServiceProtocol 方法），状态存在 VoiceService，不存在监听器上，因为监听器会被重建。
ASR engine 不再共享——会议加载自己的 Qwen 实例，结束即 `unload()`。

### 服务内部结构（2026-07-03 重构后：facade + 协作者）

两个 Service 均为 facade（conform Protocol、持全部 @Published、持协作者强引用），协作者经 weak 回引读 facade：
- **VoiceService（~1020行）** + `Backend/Voice/`：VoiceAudioChunkStore（线程安全音频缓冲）、AudioEngineController（引擎生命周期+tap+输入设备）、TranscriptionPipeline（转写→注入→润色，**含 MLX reclaim**）、FeedbackSoundPlayer（反馈音）
- **MeetingService（~490行）** + `Backend/Meeting/`：MeetingAudioPrimitives（线程安全原语）、MeetingTranscriptWriter（markdown+软合并）、MeetingRecordingLoop（录音循环+VAD 切段）、MeetingMixer（混音+回声判断）、MeetingSegmentTranscriber（段转写，**含 MLX reclaim**）
- 红线：@Published 只许在 facade；startGeneration / pendingTranscriptionTask 守卫留 facade；SCStreamOutput conformance 留在 MeetingService extension（转发给 loop）

### 文本后处理回归测试

改 `FillerRemover` / `ITNProcessor` / `TextProcessor` 后必跑 `bash scripts/test-text.sh`（几秒，不用构建 App）。发现新的误改 → 先往 `tests/text/main.swift` 加一条用例再修。

### 安全修改区域（改了不影响其他模块）

| 文件 | 可以安全修改的范围 |
|------|-----------------|
| `Backend/Voice/VoiceService.swift` 及其 4 协作者 | 内部实现逻辑（不改 Protocol 接口、守住上面"服务内部结构"红线的前提下） |
| `Backend/Meeting/MeetingService.swift` 及其 4 协作者 | 内部实现逻辑（同上） |
| `Frontend/Tabs/SettingsTab.swift`（GeneralTab）+ `Sections/` | 只影响设置页（含权限、关于、开机启动） |
| `Frontend/Tabs/VoiceTab.swift` + `Sections/VoiceSettingsSection*` | 只影响听写页 |
| `Frontend/Tabs/HistoryTab.swift` | 页面布局和交互（只影响历史页） |
| `Frontend/Tabs/MeetingTab.swift` | 页面布局和交互（只影响会议页） |
| `Frontend/Tabs/HomeTab.swift` | 只影响首页（状态 + 今日统计 + 最近输入） |
| `Backend/Services/HistoryManager.swift` | 内部 SQLite 逻辑（不改 actor 接口的前提下） |
| `Backend/Services/PermissionManager.swift` | 内部实现（不改 Protocol 接口的前提下） |

### 修改守则

1. **改共享组件前**：先 grep 所有消费方，确认修改不会破坏它们
2. **改 VoiceService 内部结构前**：跨服务只剩 `setMeetingActive(_:)` 协议方法一条通道（ASR engine 已不再共享）
3. **改 RecordingOverlayPanel 的 show/hide 逻辑前**：注意动画 completionHandler 的异步竞态（见已知问题）
4. **改 Protocol 接口**：前后端必须同步更新，编译验证
5. **改 Types/枚举**：全局搜索所有 switch/case，确认无遗漏
6. **改完后必须自动构建并重启应用**（用户不使用 Xcode，所有操作由命令行完成）。**只走 Release 构建 + `/Applications/Voice Brother.app` 固定路径**，否则 TCC 权限每次重建都会被 macOS 重置（详见下面"为什么必须 Release"）：
   ```bash
   # 0. 先 resolve 依赖并给 speech-swift 打 cache-fast-path 补丁（幂等，必须在 build 前）
   xcodebuild -resolvePackageDependencies \
     -project "~/IDE project/Voice Brother/VoiceBrother.xcodeproj" \
     -scheme VoiceBrother \
     -derivedDataPath "~/IDE project/Voice Brother/build/.tmp-build" \
     -skipPackagePluginValidation
   bash "~/IDE project/Voice Brother/scripts/patch-speech-swift.sh"

   # 1. Release 构建到临时路径（关掉 base entitlements 注入，避免 get-task-allow）
   xcodebuild build \
     -project "~/IDE project/Voice Brother/VoiceBrother.xcodeproj" \
     -scheme VoiceBrother \
     -configuration Release \
     -derivedDataPath "~/IDE project/Voice Brother/build/.tmp-build" \
     -skipPackagePluginValidation \
     CODE_SIGN_IDENTITY="VoiceBubble Dev" \
     CODE_SIGN_STYLE=Manual \
     DEVELOPMENT_TEAM="" \
     CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO

   # 2. 关闭旧实例 + ditto 覆盖到 /Applications + 清理临时目录
   # 用 osascript 干净退出（触发 applicationWillTerminate → 写 [Lifecycle] clean exit
   # 并清除 dirty-flag）。pkill 发 SIGTERM 不触发该回调，会在日志里留一条假的
   # "previous session ended ABNORMALLY"。osascript 失败（app 卡死）才 fallback 到 pkill。
   osascript -e 'quit app "Voice Brother"' 2>/dev/null || true
   sleep 1
   pkill -x "VoiceBrother" 2>/dev/null || true
   rm -r "/Applications/Voice Brother.app" 2>/dev/null
   ditto "~/IDE project/Voice Brother/build/.tmp-build/Build/Products/Release/VoiceBrother.app" "/Applications/Voice Brother.app"
   rm -r "~/IDE project/Voice Brother/build/.tmp-build"

   # 3. 启动新版
   open "/Applications/Voice Brother.app"
   ```
   **每次修改代码后都必须执行这三步**，不要只构建不重启，也不要让用户手动去操作。
   构建末尾偶尔会报 `accessing build database ... disk I/O error`（LaunchServices 注册步骤的小故障），**不影响产物**，已签名好的 .app 会照常生成，忽略即可。
   ⚠️ 它会连带打出 `** BUILD FAILED **` 且 **exit code 65** —— 看着像致命错误，**不是**。判据只有一个：`Build/Products/Release/VoiceBrother.app/Contents/MacOS/VoiceBrother` 的**修改时间是不是本次构建**（是就是成功，直接 ditto 部署；光「在」不算，目录里可能躺着上次的旧产物）。别去查磁盘空间 / 沙盒 / TMPDIR / Xcode 组件，全都不是原因（2026-07-25 为此白排查半小时）。真正的构建失败长这样：`error:` 行里有源文件路径和行号。升级 Xcode 后的真错：`cannot execute tool 'metal' due to missing Metal Toolchain` → 跑 `xcodebuild -downloadComponent MetalToolchain`。下载不动时加 `-IDEBuildingContinueBuildingAfterErrors=YES`，可沿用 `build/.tmp-build` 里已有的 `default.metallib`（mlx-swift 版本没变才行），此时**别删 `.tmp-build`**。另一种真错是 `database is locked` —— 那是**另一个会话在同目录并发构建**，等它跑完即可，别 kill。

   **为什么必须 Release 而不是 Debug**：Debug 构建的 entitlements 自动注入 `get-task-allow=true`（允许 lldb 附加），macOS TCC 把带这个 flag 的 binary 视为"可被任意篡改"，**不持久缓存敏感权限**（辅助功能 / 输入监控），每次重建都会要求重新授权 → 弹密码。Release 构建 + `CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO` 干净 entitlements + 固定 `/Applications` 路径 = TCC 按 designated requirement 长期缓存权限，重建多少次都不弹。

## 外部依赖补丁（SPM checkout patch）

### speech-swift `HuggingFaceDownloader.downloadWeights` 加 cache-fast-path

**打法（2026-06-10 起自动化）**：`scripts/patch-speech-swift.sh` 在构建第 0 步自动打（见上方构建命令），锚点字符串替换、幂等。**不再需要手工重打**——构建流程本身每次 resolve 后都会重新打。

> 历史教训：补丁曾只手工打在 DerivedData 里，而实际构建用的 checkout 在 `build/.tmp-build/SourcePackages`（且每次构建后被 rm），导致补丁静默蒸发、文档却声称生效（2026-06-10 harness 体检发现线上版本一直没补丁）。**补丁必须长在构建流程里，不能长在某个会被删的目录里。**

**为什么打这个补丁**：原版每次启动都调 `hub.snapshot()`，命中缓存的情况下仍然向 HuggingFace 发 6+ 次 HEAD 请求验证 etag。国内网络下额外多花 5-30 秒，体感"模型启动太久"。

**补丁内容**：
1. 在 `downloadWeights` 函数开头增加 `if isLocalCacheComplete(...) { progressHandler?(1.0); return }`
2. 新增静态方法 `isLocalCacheComplete(directory:additionalFiles:)`，检查 config.json + 至少一个 .safetensors + 所有非 glob 的 additionalFiles + `.cache/huggingface/download/*.metadata` 都存在

**判断完整性的依据**：HF metadata 文件只有在下载完整成功且写入 commit_hash/etag 后才会生成，所以它存在 ⇔ 文件不是半成品。

**锚点失配时**：speech-swift 上游改了 `HuggingFaceDownloader.swift` 会让脚本报错退出（不会静默跳过），此时参照脚本内的两段 Swift 代码人工重新移植。

**根治方向**：往 speech-swift 上游提 PR 加 `localFilesOnly: Bool` 参数，命中缓存时跳过 hub.snapshot。

## 已知问题（待修复）

### ✅ 已修：P0 RecordingOverlayPanel 动画竞态
已通过 `showToken` 引用计数解决。hide 的 completionHandler 在 token 变化时 bail out，不会再把新 show 的状态擦掉。

### ✅ 已修：ASR 共享竞态（已彻底消除）
会议不再借用 VoiceService 的 engine——`MeetingService` 固定用 `ASRModel.terms`
加载自己的 Qwen 实例（`.preparing` 状态下加载，结束时 `unload()`）。两个服务的 ASR engine
完全独立，不存在共享竞态。MeetingService.cleanup 仍 await 自己的 `pendingTranscriptionTask`。

### ✅ 已修：P0 MLX cache 失控（22+ GB RSS）
**症状**：长时间使用后进程 RSS 涨到 20+ GB，最终触发 swap 颠簸。
**根因**：MLX 默认 `cacheLimit = memoryLimit`（32GB Mac 上几乎等于无限制）。每次 `transcribe` 的音频长度不同 → 中间张量/KV-cache buffer 形状不同 → MLX 的 buffer 池**无法复用**变形 buffer，全部缓存沉积。文档原话："by the end of a long inference run, you may see several GB of cached memory ... if cache memory is unconstrained"。
**修复**：新增 `Backend/Voice/MLXMemoryGovernor.swift`，启动时 `MLX.Memory.cacheLimit = 256 MB`，每次转写后调 `Memory.clearCache()`。接入点：
- `VoiceBrotherApp.init()` 调 `configure()`
- `VoiceService.transcribeAndInject` / `runPreviewTranscription`、`MeetingService.transcribeSegment`、`MeetingRetranscriber` 在转写完成后调 `reclaim()`
- 调 `snapshotDescription()` 写日志便于回归监控

**验证方法**：观察 `~/Library/Logs/VoiceBrother/debug.log` 中 `MLX active=... cache=...`，正常时 cache 应在每次转写后回到 0。
**回归红线**：如果 active 持续上涨（不只是 peak），说明有新的 MLX 数组被作为长期持有的属性挂住了。

### ✅ 已修：显示主窗口点击无效
主窗口由 `WindowGroup` 改为单实例 `Window(id:"main")`——WindowGroup 窗口关闭即销毁、从 NSApp.windows 移除，菜单"显示主窗口"的遍历兜底因此空跑。改用 `MainWindowOpener` 单例桥接 SwiftUI `openWindow`，菜单 / ⌘, / Dock 重开三条路径统一走它。**不要改回 WindowGroup。**（`WindowCornerRadius.swift` 已有同名 `WindowAccessor`，桥故命名 MainWindowOpener 避让。）

### ✅ 已修：自学习引擎误学常用词 + 坏规则夜间复活
学习规则有**两条独立来源**，排查误学必须都查：
1. App 内 `CorrectionLearningEngine`（HistoryTab 编辑触发，有 `nonLearnableTerms` 黑名单 + `applyReplacements` 对纯 ASCII `from` 按词边界匹配，防 `20` 误伤 `2026`）
2. `extensions/dynamic-hotwords/update_hotwords.py` —— **launchd 每晚 22:00** 从 history.db 挖规则，`defaults write` 直接写进 UserDefaults 手动区并**重启 app**；app 启动时 `migrateOrphanedLearnedRules` 把它们搬进 learned_rules.json

「好了→我的ext」反复复活的根因 = 路径 2 绕过 learn() 的黑名单闸。已修（2026-06-10）：脚本端 `is_replacement_candidate` 加 `CJK_NON_LEARNABLE` 黑名单 + 修 `isalnum()` 误把汉字当字母数字（限定 ASCII，恢复"拒中文→中文规则"原意）；app 端 `evictNonLearnableRules()` 启动清扫兜底。
**回归红线**：① 黑名单闸必须在 `learn()` 的 REVERT 分支**之后**，否则 `to` 是常用词的已学规则永远撤不掉；② Swift 与 Python 两份黑名单需手动同步；③ learning.log 里若再现 22:00 MIGRATE 行带常用词规则 = 复活回路回归。坏规则数据 + 清理见 memory。

### ✅ 已修：闲置时被系统强杀（"app 自己关了、要手动重开"）
**症状**：电脑闲置时进程消失，**无 .ips 崩溃报告**、内存健康、彻底退出（不自重启），下次启动 `[Lifecycle]` 记 `ABNORMALLY`。
**根因**：AppKit 默认给 Cocoa app 开 **Sudden Termination**，且代码从未持有任何 activity 断言 → 系统空闲回收时把它当"可回收后台进程"直接 SIGKILL，跳过 `applicationWillTerminate`（所以 clean-exit 面包屑没写 → 判异常）。对常驻菜单栏、要随时响应全局按键的工具是致命的。
**修复（2026-06-22）**：`AppDelegate.applicationDidFinishLaunching` 里 `ProcessInfo.disableSuddenTermination()` + `beginActivity([.background, .suddenTerminationDisabled, .automaticTerminationDisabled])`，token 存 `residentActivityToken` 强引用挂整个进程生命周期。
**回归红线**：① `residentActivityToken` 必须是 AppDelegate 的长期属性，删了 / 改成局部变量 → 断言立即释放，空闲强杀复活；② 验证看 `grep -c ABNORMALLY ~/Library/Logs/VoiceBrother/debug.log` 闲置一两天不再涨。
**注**：确切 kill 信号需 `log show` 读统一日志确认，本次修复基于配置层强推断（签名有效、内存健康、非 OOM、非 relaunchApp 自重启均已排除）。

### ✅ 已修（2026-07-03 重构）：P1 穿透 + P2 胖文件 + 上帝对象 + 浮窗依赖反转
- P1：VoiceServiceProtocol 加 `setMeetingActive(_:)`，MeetingService 5 处穿透全部改走协议
- P2：VoiceSettingsSection 1109→7 文件、HistoryTab 848→7 文件，全部 ≤250 行
- 上帝对象：VoiceService 2234→facade 1021 + 4 协作者；MeetingService 1368→facade 489 + 4 协作者（见"服务内部结构"）
- 依赖反转：后端 23 处 `RecordingOverlayPanel.shared` 直调改走 `Shared/OverlayPresenting.swift` 协议注入
全程纯结构重组、零行为变更；三轮独立验收（构建绿 + 高危块逐行 diff 等价 + 红线 grep 全过）。

### ✅ 已修（2026-07-09）：学习管道空转 —— 配对层是坏的 + 学不到东西

**实证的两个病**：
1. 6–7 月 11739 次转写，用户手动纠错 **0 次**，`learned_rules.json = []`。用户对大模型说话，错字被 LLM 意会 → 没动机去历史页手动改 → 学习引擎输入为空。
2. `update_hotwords.py` 的旧配对（时间窗 ±90s + Levenshtein 挑最近）**全是乱配**：590 对里 `dist==0` 有 **0** 对；一条 user msg 被 5 条 ASR 记录抢配。北极星 `mean_edit_rate≈0.54` 测的是乱配率，不是编辑率。已 `os.rename` 归档为 `edit_distance_daily.json.v1-invalid`，**不要当历史数据读**。

**三段修复**（引擎无关，全部在 ASR 输出之后）：

| 层 | 文件 | 作用 |
|---|---|---|
| 运行时吸附 | `Backend/Voice/HotwordSnapper.swift` | `G L M`→`GLM`、`simu link`→`simulink`。normalize **完全相等**才吸附 → 零误伤 |
| 学习闸门 | `Backend/Voice/PhoneticGate.swift` | 发音不相近就不学。独立拦住 `好了→我的ext` 类事故，不再只靠停用词表 |
| 信号源 | `extensions/cc-prompt-log/` hook + `update_hotwords.py` 的 `mine_anchored_pairs()` | hook 记下每次提交的 prompt 原文 → 锚定对齐 ASR 注入文本 → diff 出真错字；锚定失败的送 GLM 复核 |

**两份词表，不是一份**（`CorrectionLearningEngine`）：
- `officialSpellings()` = 热词 ∪ 手动规则 `to` ∪ **已学规则 `to`** —— 吸附器的目标词，谁引入的都算
- `admissionWhitelist()` = 热词 ∪ 手动规则 `to` —— PhoneticGate ch3 的白名单，**只认外部来源**

**回归红线**：
0. `admissionWhitelist()` 绝不能含已学规则的 `to`。否则 ch3 退化成「这条规则的目标词在词表里，因为这条规则在」，每条 ASCII 目标的坏规则都**自我批准**。实测 `好了 → 我的ext` 走到 ch3：`contains("我的ext")` 真（它是自己的 `to`）+ `isMostlyASCIIAlnum` 真（3/5）→ 放行，`evictNonLearnableRules()` 清扫失效。也**不能**改写成 `officialSpellings().subtracting([rule.to])`：`cloud → Claude` 的 `Claude` 同时由热词表提供，按字符串抹掉会误杀这条合法规则。排除的是「已学规则这一来源」，不是某个字符串。Python 侧 `known_targets()` 是同一份语义的镜像。
1. `PhoneticNormalize.key()` 是 **唯一** normalize 实现，snapper 和 gate 共用。别在任一侧再写一份。
2. `PhoneticGate.swift` 是**权威**；`update_hotwords.py` 的 `phonetic_gate()` 是**故意放宽**的镜像（pypinyin 逐字 `heteronym=True` 读音集合求交）。因为 pypinyin 读「朴」为 `piao`、Swift `CFStringTransform` 读为 `pu` → 同一对 `质朴→智谱` 两侧判决相反。**宽→严是安全方向**：Python 多捞，Swift 终审，`evictNonLearnableRules()` 每次启动清扫。反过来会静默漏学。
3. `PhoneticGate` 的 ch2（纯 CJK）必须**就地 return**，不许下落到 ch3。
4. 吸附器必须跑在 `applyReplacements` **之后**（`TextProcessor.process()` 返回后）。否则 `code x` 先被吸附成热词 `Codex`，用户显式规则 `code x → CodeX` 永远匹配不到。这条顺序收在 `TranscriptionPipeline.processTranscript()` 一个函数里——云端 / 本地两条 ASR 路径都调它，**不要再在别处重写这段后处理**。
5. **连续单字符 token 是原子段**，不许从中间截。生产语料实测：不加这条会把 `A P I key` 吸成 `A PI key`、`K I C A D` 吸成 `K IC A D`（短热词 `PI`/`IC`/`DC` 从长串中间命中）。
6. **只差大小写的不吸附**。热词表里有 `Wait`/`Actually`/`skill`/`token` 这类普通英文词，否则 `please wait`→`please Wait`。
7. `cc_prompt_log.py` 必须**完全静默**（UserPromptSubmit 的 stdout 会被注入模型上下文）且时间戳必须是 **UTC + `Z`**（`time.gmtime()`）。history.db / DebugLog / learning.log 全是 UTC+Z（实测 11067/11067 行）。写本地时间 → 锚定整体错开 9 小时、一条配不上、**不报任何错**。
8. GLM 复核喂的是 `raw_text`（ASR 原文）不是注入文本，否则挑出的是 polish 产物，随后被 `raw_text` 回查全部打掉，白花钱。缓存 `state/glm_cache.json` 按 `sha1(raw_text)` 键，删了会对同一批失败样本重复计费。
9. 机械候选与 GLM 候选**同一条闸门链、零豁免**（`passes_gate_chain`），频次闸 ≥2 在合并后的 `rule_counts` 上统一施加 → GLM 单次命中无法自我晋升。
10. **所有时间窗口一律 `datetime.utcnow()`**。history.db 的 `created_at`、Claude jsonl 的 `timestamp`、hook 的 `ts` 全是带 Z 的 UTC。拿 `datetime.now()` 去比会把窗口前端砍掉 9 小时（JST），静默丢数据。DB 行只从 `_load_history_rows()` 一处进来。
11. 锚定循环只有一份：`anchor_segments()`。`calibrate_anchor.py` 必须消费它而不是复制它——校准脚本是给生产算法打分的，各写一份就会给另一个算法打分。

**新产物**：`~/Library/Application Support/VoiceBrother/learning/` 下 `prompt_submissions.jsonl`（hook 写，0600，保留 35 天）、`snapper_hits.json`（吸附命中记账）。
**校准**：`extensions/dynamic-hotwords/calibrate_anchor.py`（只读）。判死判活看 `dist0 占比`——旧管道 0%，新管道 96.1%。

### ✅ 已查清（2026-07-25）：Apple 档拿不到热词，以及模型按语言分包

**Apple 档没有 ASR 级热词偏置，这是引擎边界，不是实现漏接。** `AppleASREngine.transcribeModern` 的 `context` 参数确实没往下传，但接上也没用：`AnalysisContext.contextualStrings[.general]` 在 macOS 26.5.1 上实测是 no-op —— 经 `analyzer.setContext(_:)` 在 `analyzeSequence` 前设好短语表，输出与不设时**逐字节相同**（`Simulink`→`Simuling`、`KiCad`→`hetet`(zh-CN) / `KeyCat`(en-US)，给不给热词都一样）。真要定制词汇得用 `SFCustomLanguageModelData`（预编译语言模型）。**别看到这个 API 就接上，先拿 fixture 验。**

**新引擎每种语言是一个独立模型资产**，不是一个模型认所有语言。可用性判据只有 `SpeechTranscriber.installedLocales`——`AssetInventory.status(forModules:)` 对**已装**的 zh-CN 也报 `.supported`（它掺了 locale reservation），拿它当判据会把所有语言误踢去 legacy。资产缺失时 `analyzeSequence` 抛的是**误导性**的 `Audio format is not supported`（同一个 WAV 换已装 locale 就正常）。已修：缺失则后台 `AssetInventory` 下载 + `reserve`，本轮降级 legacy，每 locale 每次启动只发一次请求。
locale 表用 `zh-CN` 不用 `zh-Hans`：后者在 SFSpeechRecognizer 里会解析成 `zh-CN`（等价），但永远匹配不上 `installedLocales`。

**档位由用户自选，别自动切（2026-12-22 查得当前是 `Qwen3-ASR-0.6B`；同日经用户同意换成 `1.7B 术语模式`）。** 2026-07-25 两次把它改成 1.7B，用户两次改回（先 0.6B 再 apple_speech）。选哪档都尊重；提升效果走后处理和替换规则，不是劝他换档。

**但数据上 Qwen 明确更好**（3546 条 0.6B vs 291 条 Apple 实测）：Apple 档 **22%** 的句子有「空格 + 全角标点」格式缺陷（`嗯 ，那你的`）、13% 有中英间怪空格，Qwen 两项分别是 0% 和 3%。Apple 唯一赢的是语气词残留（16% vs 28%），而 `TextProcessor.removeFillers` 本来就在做这事，优势冗余。
**Apple 档存在补丁修不掉的一类错**：错到常用词上就无解——`Qwen`→`千万` 不能加规则（会毁掉「千万别忘了」），吸附也救不了（key 差太远）。只有 ASR 级热词偏置能防。同一个词还会有多种错法（`KiCad` 实测错成 `KSAD`/`KeyCat`/`hetet` 三种），规则数随使用线性涨且永远滞后。
**Qwen 的 MLX 路径是唯一吃热词 context 的路径**——speech-swift 的 CoreML/ANE 路径（`CoreMLASRModel`）里 `context` 出现 0 次且只有 0.6B 模型，为 ANE 升级会重演 Apple 档的短板。
1.7B 无启动代价：`fromPretrained` 0.36s（0.6B 是 0.38s，MLX 按需 mmap），6.0s 音频 1 秒内出字，RSS 1.7 GB，MLX cache 归零。

### ✅ 已修（2026-12-22）：后处理把对的话改错 + 录音链路几处静默丢失

**红线：**
1. **语气词只在语气词位置删**（句首 / 标点后 / 前后都是标点）。`额`、`就是说`、`反正`、`那个` 都会出现在实词实义里：旧版无条件删，实录里有 `额度→度`、`金额→金`、`也就是说→也`。
2. **`parseChineseNumber` 解析不了就返回 nil，不猜。** 相邻两位数字（`三四十`）、单位不递减（`五十千`）、无数字的单位（`千万`）都不是数。旧版 `五十千瓦→50瓦`、`千万别→0别`。
3. **重复折叠不碰字母数字**，否则 `10000→10`。会议与语音共用 `FillerRemover.collapseRepetitions`，别再写第二份。
4. **`AVAudioConverter` 的输入块每个 buffer 只给一次**，第二次返回 `.noDataNow`。一直给 `.haveData` 会让每段录音开头约 100ms 重复。
5. **超时不能用 `withTaskGroup` 竞速**——它会等所有子任务，阻塞的 transcribe 不结束就永远不返回。
6. `QwenASREngine` 的 transcribe / unload 必须走同一把锁。
7. CGEventTap 回调返回原事件用 `passUnretained`，`passRetained` 每次按键泄漏一个 CGEvent。
8. 会议的输入设备切换靠 `AVAudioEngineConfigurationChange` 重建麦克风，系统音频中断靠 `SCStreamDelegate`，两者都必须让用户看见。
9. 会议 WAV 用 `WAVStreamWriter`（每次写入都刷新文件头），别换回 `AVAudioFile`——后者只在关闭时写长度，进程被杀后文件打开是 0 帧。
10. `VoiceService.start()/stop()` 每次都推进 `startGeneration`，加载完成后必须核对，否则加载途中换模型会被旧模型顶掉。
11. 学习引擎用**用户看到的文本**和编辑结果做 diff，`rawText` 只用来确认错字来自 ASR。用原文做 diff 会让反向编辑撤不掉规则。
12. 夜间脚本：转写不足 100 条不重挖热词；会议录制中不写入、不重启 app；设置页增删的热词由 `sync_manual_from_app()` 同步，基准是 `last_run.json` 的 `final`，所以它只能在真写入后保存。
13. 历史清理只在有更新的记录时才执行，否则久不用后首次启动会清空全部历史。

14. macOS 的 `cp -R dir/ dst/` 只复制内容，模型会散落一层、App 找不到。复制模型目录看清结尾斜杠。
15. `theme.destructive` 是文字色（深色模式下是白色），拿它当按钮底色时文字不能再写白色。

### 界面与使用逻辑（2026-12-22 重做）
**红线：**
1. 识别中允许按下录下一句（`handleKeyPress` 的 `canOverlap`）。真实使用 44% 的句子在上一句结束后 1 秒内开始，旧版直接拒绝，连说 5 句丢 2～4 句。结果靠 `pendingASRTask` 串行，保证顺序且模型不被并发调用。流式云端引擎一次只有一个会话，仍要等。
2. 流水线结束只能调 `voice.transcriptionSettled()`，不许直接写 `state = .ready`——那时下一句可能在录，或服务已关。提示走 `notifyUnlessRecording`。
3. session / appContext 作为参数传给 `transcribeAndInject`，别从 `voice` 上读，读到的是下一句的。
4. 新热词插在**最前**，只有前 `asrContextHotwordCap`（30）个传给模型；夜间脚本 `sync_manual_from_app` 同样放最前。
5. 新规则由 `insertRule` 放到会遮蔽它的短规则之前，别改回 append。
6. 图标源是 `AppIcon.icon`（深浅两版）。系统默认图标样式不会用深色版，`DockIconController` 在深色系统下换；用户选过图标样式就不插手。启动时别再强设 `.icns`。
7. 语音服务从 `AppDelegate.applicationDidFinishLaunching` 启动，`openWindow` 从 `MainCommands` 取，都别放回窗口里：登录项启动时系统不建窗口（实测），放窗口里就是开机后按键没反应、菜单打不开主窗口。
8. 模拟 `⌘V` 时松开事件的 flags 必须是空。带着 `.maskCommand` 会让系统一直认为 ⌘ 按着（实测），鼠标触发键随即被自己的修饰键保护拒绝，真机连说 5 句只出 1 句。假麦克风的测试发现不了，改注入逻辑后要真机连说验证。
9. 键盘触发键按住时不注入（等松手），鼠标键不用等。
10. 夜间脚本重启 app 必须确认进程真的起来：刚退出就 `open` 会报 -600。
11. 字号只用 `SettingsUI.swift` 里的 `Font.vb*`，首页大标题等处用 `vbSong(字号)`。

### 耳机与外放（2026-12-23）
**红线：**
1. 蓝牙耳机是系统输入时默认改用电脑麦克风（`builtInMicOverride`，设置页可关）。打开耳机麦克风会让整副耳机切到通话音质，声音变小变闷。合盖时内置麦被硬件切断，自动用回耳机。
2. 指定输入设备后必须等到 `AVAudioEngineConfigurationChange` 再启动引擎，否则约一半概率引擎自停且无声（实测）。取格式用 `inputFormat`，`outputFormat` 仍是默认设备的。
3. 设备变更是否要重建用 `needsRebuild` 判断：格式变了以后 `isRunning` 可能仍为 true 但没有数据。重建时清 `lockedInputChannel`，新设备声道少会越界。
4. 会议混音只走 `MeetingMixer`。两路长度不等时留到下一轮，别补静音；增益慢速跟随，别逐窗归一化（会把底噪放到人声大小）；外放时麦克风里主要是对方声音就关掉麦克风。模拟对话错字率：戴耳机 22.2% → 5.6%，外放 11.8～14.5% → 4.6～4.8%。
5. 麦克风启动报 `2003329396`：先查 `coreaudiod` 日志有没有 `mlock failed`，那是整机锁定内存快到上限（别的程序占了显存），不是麦克风被占用。`log` 要写 `/usr/bin/log`，zsh 有同名内建。
6. `--retranscribe` 默认模型必须是本机已有的，否则会静默下载几 GB。

### 全面审查（2026-12-24）
**红线：**
1. 按键监听常驻，和听写开关无关（双 ⌘ 录音靠它）。`VoiceService.stop()` 不许销毁它；听写关着或会议中靠 `isDictationSuppressed` 放行按键。改触发键、重新授权辅助功能后调 `startKeyboardListener()` 重建，不用重载模型。
2. ITN 的数学符号只在两侧都是数字或变量时转换，「平方 / 次方 / 大于 / 点 / 整 / 十分」都是日常词（旧版 `水平方向→水²向`、`第二次方案→第²案`）。拿不准就不转。
3. 剪贴板恢复要沿用上一句存下的原内容（`pendingRestore`），连说时第二句读到的是自己写的字。
4. 误识别过滤只认完整提示词或至少 3 个热词，否则单说一个术语会整句消失。
5. 按住触发键 1 秒内按了别的键算快捷键，取消录音；之后算误碰。自己模拟的按键带 pid，不算。
6. 浮窗 `hide()` 后立刻 `showBriefMessage` 时 `alphaValue` 仍读到 1，必须总是重新播放淡入。
7. 写会议文件只用会抛错的 `FileHandle` 接口。旧接口抛 ObjC 异常，主线程从此卡死（实测）。
8. 录屏已开始写就不删 `.mov`，失败也留分片。开着录屏时没有语音也保留全部文件。
9. 摘要期间 `state` 已是 `.idle`，要看 `isSummarizing`。夜间脚本看标记文件 `VoiceBrother/summarizing`，超过 30 分钟视为残留。
10. 用户撤销的学习规则记在 `learning/rejected_rules.json`，Swift 和夜间脚本两侧都要过滤。
11. 重启 App 走 `PermissionManager.relaunchApp`，旧进程退出后才拉起新的，否则取消退出会留下两个实例。

### 安装包与首次引导（2026-12-24）
`SIGN_IDENTITY="VoiceBubble Dev" bash scripts/package.sh` → `dist/` 下完整版（自带 1.7B，约 2 GB）和轻量版两个 dmg。
**红线：**
1. 不许自动下载模型，用户可能在用手机流量。只有写着「下载」的按钮能触发：听写走 `VoiceService.start()`，录音走 `MeetingService.downloadModel()`。App 自己启动、换模型一律走 `autoStart()`，缺模型就提示。
2. 自带模型在 `Contents/Resources/Models/<HF id>`，由 `patch-speech-swift.sh` 的补丁优先读取。包内只读，不许往里写。
3. App 文件名必须是 `Voice Brother.app`，否则访达不显示「说吧」。
4. 每次发布用同一张签名证书，换证书后用户要重新授权。
5. 屏幕录制是可选权限，不许挡住听写的引导和测试。只有录音页提示缺它。
6. 版本号由打包脚本写进 Info.plist，「关于」直接读。
7. 推荐规则在 `ModelStore.recommended`，纯函数，改了要覆盖内存和空间的边界。
8. `stop()` 必须取消 `startTask`，否则界面停了、后台还在下。
9. 下载的续传和进度靠 `patch-speech-swift.sh` 给 swift-huggingface 打的补丁：原版断线从头下，大文件全程没有进度（异步下载收不到 `didWriteData`）。续传记录只在内存里，退出 App 或点取消后从头下。
10. 测下载不用外网：`HF_ENDPOINT` 指向本机服务器，用已有模型文件，再用 `sandbox-exec` 只放行 localhost。
11. 安装包不许带本机用户名：调试信息里有源码路径，打包脚本先 `strip` 再检查，命中就停。验证要扫二进制全文，`strings | grep` 会漏。

### 唯一的本地模型（`ASRModel.terms`，2026-12-24 起）
`MoYoYoTech/Qwen3-ASR-1.7B-TermFT-MLX-8bit`，听写和录音共用，界面叫「中英混合」。用户要求只留这一个，0.6B 和原版 1.7B 已从代码移除；另有「系统自带」（Apple）作不下载的备选，录音不能用它。
- 旧设置里存着已移除的模型 → `ASRModel(stored:)` 归到 `terms`。
- 90 条合成语音（带 App 热词）：0.6B 错字率 7.5% / 术语 72%，原版 1.7B 6.1% / 77%，术语模式 **3.2% / 87%**，中位耗时 108 / 234 / 344 ms。
- 代价：真实含日语录音 5 段各 70 秒，文字比原版 1.7B 少约 18%，偶尔循环输出。要改善日语就把原版 1.7B 加回来给录音用。

## 注意事项

- 会议纪要的转写**只执行语气词过滤**，不执行替换规则，不传热词
- 替换规则必须存储为**有序数组**，不能用 Swift Dictionary。**顺序有语义**：`applyReplacements` 按数组顺序逐条施加，所以只要一条规则的 `from` 是另一条 `from` 的前缀/子串，短的必须排在长的**后面**，否则短的先吃掉文本、长的**静默失效**。实测（2026-07-25）：`cloud → Claude` 排在 `cloud code → Claude Code` 前面，导致后者从来没生效过（`cloud code` 先变 `Claude code`）。新增规则**别只往末尾追加**——追加完要检查是否被已有的短规则遮蔽。判据带边界：纯 ASCII 的 `from` 走 `(?<![0-9A-Za-z])…(?![0-9A-Za-z])`，所以 `cloud` 不会命中 `cloudcode`（后面紧跟字母），但会命中 `cloud code`（后面是空格）。
- 剪贴板恢复前必须检查 `changeCount` 防止竞态
- 双 Command 触发会议时，正在进行的语音录音**立即取消**
