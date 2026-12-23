[English](README.en.md) | 简体中文

<div align="center">

# 说吧

**按住说话，松开成文。中英混着说，也写得对。**

[![License: PolyForm Noncommercial](https://img.shields.io/badge/License-PolyForm%20Noncommercial-orange.svg)](LICENSE)
[![Platform: macOS 14+](https://img.shields.io/badge/macOS-14%2B-black.svg)](#安装)
[![Chip: Apple Silicon](https://img.shields.io/badge/%E8%8A%AF%E7%89%87-Apple%20Silicon-555555.svg)](#安装)
[![Inference: 本地识别](https://img.shields.io/badge/%E8%AF%86%E5%88%AB-%E6%9C%AC%E5%9C%B0%E8%BF%90%E8%A1%8C-blue.svg)](#特点)

<img src="assets/demo-hold-to-talk.webp" alt="说吧，macOS 中文语音输入，按住右 Option 说话，松开后文字出现在光标处" width="860" />

</div>

<p align="center"><sub>演示动画。引号里是说的话，窗口里是实际识别结果。</sub></p>

---

## 特点

1. **按住就说，松开就有字。** 微信、浏览器、代码编辑器，能打字的地方都能用。实测 45 句，从松手到文字出现，中位时间 0.77 秒。
2. **英文术语写得对。** 把常用的专有名词加进热词表，Supabase、KiCad、Claude Code 都能按正确写法出现。
3. **说得随意，写得干净。** 「嗯」「呃」和重复的词自动去掉，「三点半」写成 3:30，「百分之五十」写成 50%。
4. **声音留在自己的电脑里。** 默认在本机识别，不用注册账号，也没有次数限制。
5. **整场会议也能转成文字。** 同时按住左右两个 ⌘ 键半秒就开始录，对方的声音和自己的声音都会录下，结束后得到带时间的文字稿。

---

## 介绍

「说吧」是一个 macOS 语音输入工具，适合每天要打很多字、中文里又常夹英文术语的人。

它不是输入法，而是常驻菜单栏的独立 App。你不用切换键盘，原来的输入法照常使用。触发键默认是右 Option，也可以换成鼠标侧键，手不用离开鼠标。

我做它，是因为当时用过的几款都差一点。微信输入法加不了热词，豆包把打字和语音绑在一起，智谱能加热词但识别慢。

用得越久，它越懂你的用词。在历史记录里改正一个错字，它会记下这条规则，下次自动改好。

<details>
<summary><b>展开全部功能</b></summary>

<br>

**语音输入**

| 功能 | 说明 |
| :--- | :--- |
| 触发键 | 左右 Command、左右 Option、Control、Shift、鼠标侧键。录音中按 ESC 取消 |
| 识别模型 | 快速（0.6B）、多语言（1.7B）、中英混合（1.7B 术语版，不支持日语）、系统自带 |
| 云端识别 | 可选火山引擎或 OpenAI Whisper，默认不开 |
| 语言 | 中文、英文、日语，可自动检测 |
| 热词 | 加入专有名词，识别时优先采用 |
| 替换规则 | 把固定的错误写法改成你要的写法 |
| AI 润色 | 默认不开。可选公众号、小红书、技术写作、正式邮件四种风格，也可以自己写要求 |
| 剪贴板 | 输入后恢复你原来复制的内容 |
| 蓝牙耳机 | 默认改用电脑麦克风，耳机音质不会变差 |

**录音转写**

| 功能 | 说明 |
| :--- | :--- |
| 声音来源 | 系统声音和麦克风同时录，腾讯会议、Zoom、微信通话都能用 |
| 文字稿 | 自动分段，写成带时间的 Markdown 文件 |
| AI 摘要 | 默认不开。开启后整理全文并生成摘要 |
| 屏幕录制 | 可同时录下画面 |
| 重新转写 | 换一个模型，对已有录音再识别一次 |

**AI 服务**

润色和摘要要用你自己的 API Key。支持智谱、Z.AI、DeepSeek、豆包、Kimi、OpenAI、Claude、OpenRouter，也可以用 Ollama 在本机运行。Key 存在只有你自己能读的本机文件里。

</details>

<details>
<summary><b>它是怎么工作的</b></summary>

<br>

1. **录音。** 按下触发键开始录，松开停止。
2. **识别。** 录音交给本机的 Qwen3-ASR 模型，由 Apple 的 MLX 框架在显卡上运行。
3. **整理。** 去掉语气词，转换数字，再套用热词和替换规则。
4. **输入。** 文字粘贴到光标处，随后恢复剪贴板。

只有在你开启云端识别时，录音才会发到网上。开启 AI 润色或摘要时，发出去的是文字。

用到的技术有 Swift、SwiftUI、MLX、Qwen3-ASR、ScreenCaptureKit 和 SQLite。

</details>

---

## 展示

下面是同一段录音在两种设置下的识别结果，**加粗**的是写错的地方。

| 说的话 | 快速模式，没加热词 | 中英混合模式，加了热词 |
| :--- | :--- | :--- |
| 把结果上传到 GitHub，千万不能开源 | 把结果上传到 **G T O P**，千万不能开源。 | 把结果上传到 GitHub，千万不能开源。 |
| DeepSeek 和 Qwen 哪个更便宜 | **Deep C** 和**鲲**哪个更便宜？ | DeepSeek 和 Qwen 哪个更便宜？ |
| 你开几个 subagent 并行去搜 IEEE 的论文 | 你开几个 **Subject** 并行去搜 **IEE** 的论文。 | 你开几个 subagent 并行去搜 IEEE 的论文。 |
| 你帮我用 KiCad 画一下这个 PCB，然后跑一遍 DRC | 你帮我用 **T CAT** 画一下这个 **T C B**，然后跑一遍 **D R C**。 | 你帮我用 KiCad 画一下这个 PCB，然后跑一遍 DRC。 |

90 段测试录音的整体结果如下。

| | 快速模式，没加热词 | 中英混合模式，加了热词 |
| :--- | :---: | :---: |
| 错字率 | 9.3% | **3.2%** |
| 英文术语写对的比例 | 60% | **87%** |

测试录音由系统朗读生成，真人说话会有出入。仍然写错的词，加一条替换规则就能改正。

<p align="center">
  <img src="assets/app-screenshot.png" alt="说吧的首页，天空颜色随时间变化，左为上午，右为晚上" width="860" />
</p>

<p align="center"><sub>界面顶部的天空随时间变化。左为上午，右为晚上。</sub></p>

---

## 仓库结构

<details>
<summary><b>展开目录</b></summary>

<!-- tree -->
```text
shuoba/
├── assets/                                              # 图片素材
│   ├── app-screenshot.png                               # 首页截图，左为上午，右为晚上
│   ├── demo-hold-to-talk.webp                           # 按住说话的演示动图
│   └── hero-banner.png                                  # 分享链接时显示的预览图
├── extensions/                                          # 可选脚本，不装不影响使用
│   ├── cc-prompt-log/                                   # 记录发给 Claude Code 的文字，用来找出识别错的字
│   │   ├── cc_prompt_log.py                             # 记录脚本
│   │   └── install.sh                                   # 安装
│   ├── dynamic-hotwords/                                # 每晚更新热词和替换规则
│   │   ├── .gitignore                                   # 忽略本机数据
│   │   ├── calibrate_anchor.py                          # 检查文字配对是否准确
│   │   ├── install.sh                                   # 安装
│   │   ├── requirements.txt                             # Python 依赖
│   │   ├── uninstall.sh                                 # 卸载
│   │   ├── update_hotwords.py                           # 更新脚本
│   │   └── verify_learned_rules.py                      # 检查学到的规则有没有错
│   └── voice-tool-research/                             # 自动调研语音识别工具
│       ├── .gitignore                                   # 忽略本机数据
│       ├── install.sh                                   # 安装
│       ├── research.py                                  # 调研脚本
│       └── uninstall.sh                                 # 卸载
├── scripts/                                             # 构建和测试脚本
│   ├── package.sh                                       # 打出完整版和轻量版安装包
│   ├── patch-speech-swift.sh                            # 让识别库优先使用自带和已下载的模型
│   └── test-text.sh                                     # 运行文本处理测试
├── specs/                                               # 设计文档
│   └── 2026-07-09-doubao-style-asr-learning-propose.md  # 自动纠错的设计方案
├── tests/                                               # 测试
│   └── text/                                            # 文本处理测试
│       └── main.swift                                   # 测试用例
├── VoiceBrother/                                        # App 源码
│   ├── AppIcon.icon/                                    # 图标源文件
│   ├── Assets.xcassets/                                 # 颜色和图标资源
│   ├── Backend/                                         # 录音、识别和存储
│   │   ├── Learning/                                    # 从手动修改中学习纠错
│   │   │   ├── CorrectionDiff.swift                     # 对比修改前后，提取规则
│   │   │   ├── CorrectionLearningEngine.swift           # 保存和管理学到的规则
│   │   │   └── LearningJournal.swift                    # 统计规则命中次数
│   │   ├── Meeting/                                     # 长时间录音与转写
│   │   │   ├── MeetingAudioPrimitives.swift             # 录音用的线程安全工具
│   │   │   ├── MeetingMixer.swift                       # 混合麦克风和系统声音
│   │   │   ├── MeetingRecordingLoop.swift               # 采集声音并按停顿切段
│   │   │   ├── MeetingRetranscribeLauncher.swift        # 重新转写的命令行入口
│   │   │   ├── MeetingRetranscriber.swift               # 对已有录音重新转写
│   │   │   ├── MeetingScreenRecorder.swift              # 录制屏幕画面
│   │   │   ├── MeetingSegmentTranscriber.swift          # 逐段识别
│   │   │   ├── MeetingService.swift                     # 录音的总控制
│   │   │   ├── MeetingSummarizer.swift                  # 生成摘要
│   │   │   └── MeetingTranscriptWriter.swift            # 写文字稿和录音文件
│   │   ├── Services/                                    # 配置、历史、权限
│   │   │   ├── ConfigManager.swift                      # 读写配置
│   │   │   ├── HistoryManager.swift                     # 历史记录数据库
│   │   │   ├── KeychainStore.swift                      # 保存 API Key
│   │   │   └── PermissionManager.swift                  # 检查和申请系统权限
│   │   └── Voice/                                       # 语音输入
│   │       ├── ASRLogger.swift                          # 记录识别过程，便于排查
│   │       ├── AppleASREngine.swift                     # 系统自带识别
│   │       ├── AudioEngineController.swift              # 控制麦克风
│   │       ├── FeedbackSoundPlayer.swift                # 播放提示音
│   │       ├── FillerRemover.swift                      # 去掉语气词和重复
│   │       ├── FocusObserver.swift                      # 判断光标是否在输入框
│   │       ├── HotwordSnapper.swift                     # 把拆开的术语合并成正确写法
│   │       ├── ITNProcessor.swift                       # 口语数字转书面写法
│   │       ├── KeyboardListener.swift                   # 监听触发键
│   │       ├── LLMClient.swift                          # 调用大模型
│   │       ├── MLXMemoryGovernor.swift                  # 限制识别占用的内存
│   │       ├── PhoneticGate.swift                       # 读音不相近的修改不学
│   │       ├── PhoneticNormalize.swift                  # 统一文字格式再比较
│   │       ├── QwenASREngine.swift                      # Qwen3-ASR 本地识别
│   │       ├── TechLexicon.swift                        # 内置技术术语
│   │       ├── TextInjector.swift                       # 把文字送到光标处
│   │       ├── TextProcessor.swift                      # 串起各步文本处理
│   │       ├── TranscriptionPipeline.swift              # 从录音到上屏的流程
│   │       ├── VoiceAudioChunkStore.swift               # 暂存录音数据
│   │       ├── VoiceService.swift                       # 语音输入的总控制
│   │       └── VolcanoASREngine.swift                   # 火山引擎云端识别
│   ├── Frontend/                                        # 界面
│   │   ├── Components/                                  # 可复用的界面部件
│   │   │   ├── AppIconImage.swift                       # 界面里的图标
│   │   │   ├── CodexButtonStyles.swift                  # 按钮样式
│   │   │   ├── ColorExtension.swift                     # 颜色和卡片样式
│   │   │   ├── CustomToggleStyle.swift                  # 开关样式
│   │   │   ├── FlowLayout.swift                         # 标签自动换行
│   │   │   ├── LLMConfigCard.swift                      # 大模型配置卡片
│   │   │   ├── LLMSwitchRows.swift                      # 大模型功能开关
│   │   │   ├── ModelOptionRow.swift                     # 识别模型选项
│   │   │   ├── MonoTextExtension.swift                  # 等宽字体
│   │   │   ├── OverlayScroller.swift                    # 滚动条
│   │   │   ├── RecordRow.swift                          # 一条听写记录
│   │   │   ├── RecordingOverlayPanel.swift              # 录音浮窗
│   │   │   ├── RecordingWaveformView.swift              # 浮窗里的波形
│   │   │   ├── SearchField.swift                        # 搜索框
│   │   │   ├── SettingsUI.swift                         # 页面、分组、行的统一样式
│   │   │   ├── SkyView.swift                            # 绘制天空背景
│   │   │   ├── Spacing.swift                            # 间距常量
│   │   │   ├── StatusBarIcon.swift                      # 菜单栏图标
│   │   │   ├── SystemSettingsIllustration.swift         # 授权步骤示意图
│   │   │   └── WindowCornerRadius.swift                 # 窗口圆角
│   │   ├── Tabs/                                        # 各个页面
│   │   │   ├── Sections/                                # 页面里的设置分组
│   │   │   │   ├── AboutSection.swift                   # 权限与版本信息
│   │   │   │   ├── GeneralSettingsSection.swift         # 通用设置
│   │   │   │   ├── LaunchSection.swift                  # 开机启动
│   │   │   │   ├── MeetingSettingsSection.swift         # 录音设置
│   │   │   │   ├── VoiceSettingsSection+ASRCloud.swift  # 云端识别
│   │   │   │   ├── VoiceSettingsSection+ASRLocal.swift  # 本地识别
│   │   │   │   ├── VoiceSettingsSection+Hotwords.swift  # 热词
│   │   │   │   ├── VoiceSettingsSection+LLM.swift       # AI 润色
│   │   │   │   ├── VoiceSettingsSection+Rules.swift     # 替换规则
│   │   │   │   ├── VoiceSettingsSection+Trigger.swift   # 触发键
│   │   │   │   └── VoiceSettingsSection.swift           # 听写设置
│   │   │   ├── HistoryTab.swift                         # 历史页
│   │   │   ├── HomeTab.swift                            # 首页
│   │   │   ├── MeetingHistoryView+Cards.swift           # 录音历史的条目
│   │   │   ├── MeetingHistoryView+Data.swift            # 录音历史的数据
│   │   │   ├── MeetingHistoryView.swift                 # 录音历史
│   │   │   ├── MeetingTab.swift                         # 录音页
│   │   │   ├── SettingsTab.swift                        # 设置页
│   │   │   ├── VoiceHistoryView+Cards.swift             # 听写历史的条目
│   │   │   ├── VoiceHistoryView+Data.swift              # 听写历史的数据
│   │   │   ├── VoiceHistoryView.swift                   # 听写历史
│   │   │   └── VoiceTab.swift                           # 听写页
│   │   ├── MainWindow.swift                             # 主窗口和侧栏
│   │   ├── MenuBarController.swift                      # 菜单栏
│   │   └── OnboardingView.swift                         # 首次使用引导
│   ├── Shared/                                          # 前后端共用
│   │   ├── AppConfig.swift                              # 全部设置项和默认值
│   │   ├── DebugLog.swift                               # 运行日志
│   │   ├── DockIconController.swift                     # 程序坞图标的深浅切换
│   │   ├── ModelStore.swift                             # 模型是否已在本机，适合哪个模型
│   │   ├── OverlayPresenting.swift                      # 浮窗接口
│   │   ├── Protocols.swift                              # 服务接口
│   │   ├── SkyPalette.swift                             # 各时段的天空配色
│   │   ├── ThemeManager.swift                           # 界面配色
│   │   └── Types.swift                                  # 公共类型
│   ├── zh-Hans.lproj/                                   # 中文名称
│   │   └── InfoPlist.strings                            # 显示名「说吧」
│   ├── Info.plist                                       # App 信息
│   ├── VoiceBrother.entitlements                        # 权限声明
│   ├── VoiceBrother.entitlements.xml                    # 权限声明的副本
│   └── VoiceBrotherApp.swift                            # 程序入口
├── VoiceBrother.xcodeproj/                              # Xcode 工程
├── .gitignore                                           # Git 忽略规则
├── AGENTS.md                                            # 开发说明
├── LICENSE                                              # 许可证
├── project.yml                                          # 工程配置
├── README.en.md                                         # 英文说明
└── README.md                                            # 中文说明
```

</details>

---

## 安装

需要 Apple 芯片的 Mac、macOS 14 或更新版本、Xcode 26 或更新版本。目前没有现成的安装包，要自己编译一次。

```bash
git clone https://github.com/Zane456/shuoba.git
cd shuoba

# 下载依赖
xcodebuild -resolvePackageDependencies -project VoiceBrother.xcodeproj \
  -scheme VoiceBrother -derivedDataPath build -skipPackagePluginValidation
bash scripts/patch-speech-swift.sh build

# 编译
xcodebuild build -project VoiceBrother.xcodeproj -scheme VoiceBrother \
  -configuration Release -derivedDataPath build -skipPackagePluginValidation \
  CODE_SIGN_IDENTITY=- CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO

# 安装并打开
cp -R build/Build/Products/Release/VoiceBrother.app "/Applications/Voice Brother.app"
open "/Applications/Voice Brother.app"
```

如果编译时提示缺少 Metal Toolchain，运行 `xcodebuild -downloadComponent MetalToolchain` 后再编译。

首次打开会从 Hugging Face 下载识别模型，默认的快速模式约 680 MB。随后按引导开启三项权限，就可以按住右 Option 说第一句话了。

| 权限 | 用途 |
| :--- | :--- |
| 辅助功能 | 识别触发键，把文字送到光标处 |
| 麦克风 | 录下你说的话 |
| 屏幕录制 | 录会议时采集系统声音，不用录音转写可以跳过 |

本项目原名 Voice Brother，所以工程和 App 的文件名仍是 `VoiceBrother`，打开后显示为「说吧」。

---

<div align="center">

如果它帮你省下了打字的时间，欢迎点一个 ⭐

感谢 [Qwen3-ASR](https://github.com/QwenLM/Qwen3-ASR)、[mlx-swift](https://github.com/ml-explore/mlx-swift) 和 [speech-swift](https://github.com/soniqo/speech-swift)

[𝕏](https://x.com/ZaneZaneZzZZ) · [小红书](https://www.xiaohongshu.com/user/profile/Zz302179383) · [GitHub](https://github.com/Zane456)

[PolyForm Noncommercial 1.0.0](LICENSE) © [Zane456](https://github.com/Zane456)，可免费用于非商业用途

</div>
