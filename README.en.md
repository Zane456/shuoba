English | [简体中文](README.md)

<div align="center">

# 说吧 (Shuoba)

**Hold a key, speak, let go. Your words are typed, even when you mix Chinese and English.**

[![License: PolyForm Noncommercial](https://img.shields.io/badge/License-PolyForm%20Noncommercial-orange.svg)](LICENSE)
[![Platform: macOS 14+](https://img.shields.io/badge/macOS-14%2B-black.svg)](#install)
[![Chip: Apple Silicon](https://img.shields.io/badge/Chip-Apple%20Silicon-555555.svg)](#install)
[![Inference: on device](https://img.shields.io/badge/Recognition-On%20device-blue.svg)](#features)

<img src="assets/demo-hold-to-talk.webp" alt="Shuoba, Chinese voice typing for macOS: hold right Option, speak, release, and text appears at the cursor" width="860" />

</div>

<p align="center"><sub>Animated demo. The quoted line is what was said. The window shows the real recognition result, with fillers removed and spoken numbers written as digits.</sub></p>

---

## Features

1. **Hold to talk, release to type.** It works wherever you can type: chat apps, browsers, code editors. Across 45 real dictations, the median time from release to text was 0.77 seconds.
2. **English terms come out right.** Add your vocabulary once, and names like Supabase, KiCad and Claude Code are spelled correctly inside Chinese sentences.
3. **Messy speech, clean text.** Fillers and repeated words are removed. Spoken times and percentages become 3:30 and 50%.
4. **Your voice stays on your Mac.** Recognition runs locally by default. No account, no usage limits.
5. **Whole meetings become text.** Hold both ⌘ keys for half a second to start recording. Both sides of the call are captured, and you get a timestamped transcript.

---

## What It Is

Shuoba is a voice typing app for macOS. It is made for people who type a lot of Chinese with English terms mixed in. The interface is in Chinese only.

It is a menu bar app, not an input method, so your current keyboard stays as it is. The default trigger is the right Option key. You can also use a mouse side button and keep your hand on the mouse.

I built it because the tools I had tried each fell short. WeChat's keyboard had no custom vocabulary, Doubao tied voice to its own keyboard, and Zhipu supported custom words but was slow.

It also learns from you. Correct a word in the history page, and the same mistake is fixed automatically next time.

<details>
<summary><b>All features</b></summary>

<br>

**Voice typing**

| Feature | Details |
| :--- | :--- |
| Trigger | Left or right Command, left or right Option, Control, Shift, or a mouse side button. Press ESC to cancel |
| Models | Fast (0.6B), Multilingual (1.7B), Chinese-English (1.7B tuned for terms, no Japanese), or Apple's built-in recognition |
| Cloud recognition | Volcengine or OpenAI Whisper, off by default |
| Languages | Chinese, English, Japanese, with auto-detection |
| Custom vocabulary | Names and terms the model should prefer |
| Replacement rules | Turn a recurring mistake into the spelling you want |
| AI polish | Off by default. Four built-in styles, or write your own instructions |
| Clipboard | Restored after every insertion |
| Bluetooth headsets | Uses the Mac's microphone by default, so headset sound quality does not drop |

**Recording and transcription**

| Feature | Details |
| :--- | :--- |
| Sources | System audio and microphone together. Works with Zoom, Tencent Meeting and WeChat calls |
| Transcript | Split into paragraphs and saved as timestamped Markdown |
| AI summary | Off by default. Cleans up the full text and writes a summary |
| Screen recording | Can record the screen at the same time |
| Re-transcribe | Run an existing recording through another model |

**AI providers**

Polish and summaries use your own API key. Supported providers are Zhipu, Z.AI, DeepSeek, Doubao, Kimi, OpenAI, Claude and OpenRouter, plus Ollama for local models. Keys are kept in a local file that only your user account can read.

</details>

<details>
<summary><b>How it works</b></summary>

<br>

1. **Record.** Recording starts when you press the trigger and stops when you release it.
2. **Recognise.** The audio goes to a local Qwen3-ASR model, running on the GPU through Apple's MLX.
3. **Clean up.** Fillers are removed, numbers converted, then your vocabulary and rules are applied.
4. **Insert.** The text is pasted at the cursor, and your clipboard is restored.

Audio leaves your Mac only if you turn on cloud recognition. AI polish and summaries send text, not audio.

Built with Swift, SwiftUI, MLX, Qwen3-ASR, ScreenCaptureKit and SQLite.

</details>

---

## See It in Action

The same recordings, recognised with two different setups. Mistakes are in **bold**.

| What was said | Fast model, no vocabulary | Chinese-English model, with vocabulary |
| :--- | :--- | :--- |
| 把结果上传到 GitHub，千万不能开源 | 把结果上传到 **G T O P**，千万不能开源。 | 把结果上传到 GitHub，千万不能开源。 |
| DeepSeek 和 Qwen 哪个更便宜 | **Deep C** 和**鲲**哪个更便宜？ | DeepSeek 和 Qwen 哪个更便宜？ |
| 你开几个 subagent 并行去搜 IEEE 的论文 | 你开几个 **Subject** 并行去搜 **IEE** 的论文。 | 你开几个 subagent 并行去搜 IEEE 的论文。 |
| 你帮我用 KiCad 画一下这个 PCB，然后跑一遍 DRC | 你帮我用 **T CAT** 画一下这个 **T C B**，然后跑一遍 **D R C**。 | 你帮我用 KiCad 画一下这个 PCB，然后跑一遍 DRC。 |

Results over 90 test recordings:

| | Fast model, no vocabulary | Chinese-English model, with vocabulary |
| :--- | :---: | :---: |
| Character error rate | 9.3% | **3.2%** |
| English terms spelled correctly | 60% | **87%** |

The recordings were made with the macOS system voices, so real speech will differ. A replacement rule fixes any term that still comes out wrong.

<p align="center">
  <img src="assets/app-screenshot.png" alt="Shuoba home page with a sky that changes through the day, morning on the left and night on the right" width="860" />
</p>

<p align="center"><sub>The sky at the top of the window follows the time of day. Morning on the left, night on the right.</sub></p>

---

## Repository Structure

<details>
<summary><b>Show the full tree</b></summary>

<!-- tree -->
```text
shuoba/
├── assets/                                              # Images
│   ├── app-screenshot.png                               # Home page, morning and night
│   ├── demo-hold-to-talk.webp                           # Hold-to-talk demo
│   └── hero-banner.png                                  # Social preview image
├── extensions/                                          # Optional scripts, not needed for normal use
│   ├── cc-prompt-log/                                   # Logs Claude Code prompts to find misheard words
│   │   ├── cc_prompt_log.py                             # The logging hook
│   │   └── install.sh                                   # Install
│   ├── dynamic-hotwords/                                # Updates hotwords and rules every night
│   │   ├── .gitignore                                   # Ignores local data
│   │   ├── calibrate_anchor.py                          # Checks text matching accuracy
│   │   ├── install.sh                                   # Install
│   │   ├── requirements.txt                             # Python dependencies
│   │   ├── uninstall.sh                                 # Uninstall
│   │   ├── update_hotwords.py                           # The update script
│   │   └── verify_learned_rules.py                      # Checks learned rules for mistakes
│   └── voice-tool-research/                             # Automated research on speech tools
│       ├── .gitignore                                   # Ignores local data
│       ├── install.sh                                   # Install
│       ├── research.py                                  # The research script
│       └── uninstall.sh                                 # Uninstall
├── scripts/                                             # Build and test scripts
│   ├── package.sh                                       # Builds the full and lite installers
│   ├── patch-speech-swift.sh                            # Uses bundled and downloaded models first
│   └── test-text.sh                                     # Runs the text processing tests
├── specs/                                               # Design notes
│   └── 2026-07-09-doubao-style-asr-learning-propose.md  # Design of the correction learning
├── tests/                                               # Tests
│   └── text/                                            # Text processing tests
│       └── main.swift                                   # Test cases
├── VoiceBrother/                                        # App source
│   ├── AppIcon.icon/                                    # Icon source
│   ├── Assets.xcassets/                                 # Colours and icon images
│   ├── Backend/                                         # Recording, recognition, storage
│   │   ├── Learning/                                    # Learns from manual corrections
│   │   │   ├── CorrectionDiff.swift                     # Turns an edit into a rule
│   │   │   ├── CorrectionLearningEngine.swift           # Stores and manages learned rules
│   │   │   └── LearningJournal.swift                    # Counts rule hits
│   │   ├── Meeting/                                     # Long recording and transcription
│   │   │   ├── MeetingAudioPrimitives.swift             # Thread-safe audio helpers
│   │   │   ├── MeetingMixer.swift                       # Mixes microphone and system audio
│   │   │   ├── MeetingRecordingLoop.swift               # Captures audio, splits at pauses
│   │   │   ├── MeetingRetranscribeLauncher.swift        # Command-line entry for re-transcription
│   │   │   ├── MeetingRetranscriber.swift               # Re-transcribes a saved recording
│   │   │   ├── MeetingScreenRecorder.swift              # Records the screen
│   │   │   ├── MeetingSegmentTranscriber.swift          # Transcribes each segment
│   │   │   ├── MeetingService.swift                     # Controls the whole recording
│   │   │   ├── MeetingSummarizer.swift                  # Writes the summary
│   │   │   └── MeetingTranscriptWriter.swift            # Writes transcript and audio files
│   │   ├── Services/                                    # Settings, history, permissions
│   │   │   ├── ConfigManager.swift                      # Reads and writes settings
│   │   │   ├── HistoryManager.swift                     # History database
│   │   │   ├── KeychainStore.swift                      # Stores API keys
│   │   │   └── PermissionManager.swift                  # Checks and requests permissions
│   │   └── Voice/                                       # Voice typing
│   │       ├── ASRLogger.swift                          # Logs recognition events
│   │       ├── AppleASREngine.swift                     # Apple speech recognition
│   │       ├── AudioEngineController.swift              # Controls the microphone
│   │       ├── FeedbackSoundPlayer.swift                # Plays start and stop sounds
│   │       ├── FillerRemover.swift                      # Removes fillers and repeats
│   │       ├── FocusObserver.swift                      # Detects a focused text field
│   │       ├── HotwordSnapper.swift                     # Rejoins split terms
│   │       ├── ITNProcessor.swift                       # Turns spoken numbers into digits
│   │       ├── KeyboardListener.swift                   # Listens for the trigger key
│   │       ├── LLMClient.swift                          # Calls language models
│   │       ├── MLXMemoryGovernor.swift                  # Limits recognition memory use
│   │       ├── PhoneticGate.swift                       # Rejects edits that sound different
│   │       ├── PhoneticNormalize.swift                  # Normalises text for comparison
│   │       ├── QwenASREngine.swift                      # Local Qwen3-ASR recognition
│   │       ├── TechLexicon.swift                        # Built-in technical terms
│   │       ├── TextInjector.swift                       # Inserts text at the cursor
│   │       ├── TextProcessor.swift                      # Runs the text processing steps
│   │       ├── TranscriptionPipeline.swift              # From audio to inserted text
│   │       ├── VoiceAudioChunkStore.swift               # Holds recorded audio
│   │       ├── VoiceService.swift                       # Controls voice typing
│   │       └── VolcanoASREngine.swift                   # Volcengine cloud recognition
│   ├── Frontend/                                        # Interface
│   │   ├── Components/                                  # Shared interface parts
│   │   │   ├── AppIconImage.swift                       # App icon inside the app
│   │   │   ├── CodexButtonStyles.swift                  # Button styles
│   │   │   ├── ColorExtension.swift                     # Colours and card style
│   │   │   ├── CustomToggleStyle.swift                  # Toggle style
│   │   │   ├── FlowLayout.swift                         # Wrapping tag layout
│   │   │   ├── LLMConfigCard.swift                      # Language model settings card
│   │   │   ├── LLMSwitchRows.swift                      # Language model switches
│   │   │   ├── ModelOptionRow.swift                     # Recognition model option
│   │   │   ├── MonoTextExtension.swift                  # Monospaced text
│   │   │   ├── OverlayScroller.swift                    # Scroll bar
│   │   │   ├── RecordRow.swift                          # One history row
│   │   │   ├── RecordingOverlayPanel.swift              # Recording overlay
│   │   │   ├── RecordingWaveformView.swift              # Waveform in the overlay
│   │   │   ├── SearchField.swift                        # Search field
│   │   │   ├── SettingsUI.swift                         # Page, group and row styles
│   │   │   ├── SkyView.swift                            # Draws the sky
│   │   │   ├── Spacing.swift                            # Spacing constants
│   │   │   ├── StatusBarIcon.swift                      # Menu bar icon
│   │   │   ├── SystemSettingsIllustration.swift         # Permission guide drawing
│   │   │   └── WindowCornerRadius.swift                 # Window corners
│   │   ├── Tabs/                                        # Pages
│   │   │   ├── Sections/                                # Settings groups
│   │   │   │   ├── AboutSection.swift                   # Permissions and version
│   │   │   │   ├── GeneralSettingsSection.swift         # General settings
│   │   │   │   ├── LaunchSection.swift                  # Launch at login
│   │   │   │   ├── MeetingSettingsSection.swift         # Recording settings
│   │   │   │   ├── VoiceSettingsSection+ASRCloud.swift  # Cloud recognition
│   │   │   │   ├── VoiceSettingsSection+ASRLocal.swift  # Local recognition
│   │   │   │   ├── VoiceSettingsSection+Hotwords.swift  # Hotwords
│   │   │   │   ├── VoiceSettingsSection+LLM.swift       # AI polish
│   │   │   │   ├── VoiceSettingsSection+Rules.swift     # Replacement rules
│   │   │   │   ├── VoiceSettingsSection+Trigger.swift   # Trigger key
│   │   │   │   └── VoiceSettingsSection.swift           # Dictation settings
│   │   │   ├── HistoryTab.swift                         # History page
│   │   │   ├── HomeTab.swift                            # Home page
│   │   │   ├── MeetingHistoryView+Cards.swift           # Recording history rows
│   │   │   ├── MeetingHistoryView+Data.swift            # Recording history data
│   │   │   ├── MeetingHistoryView.swift                 # Recording history
│   │   │   ├── MeetingTab.swift                         # Recording page
│   │   │   ├── SettingsTab.swift                        # Settings page
│   │   │   ├── VoiceHistoryView+Cards.swift             # Dictation history rows
│   │   │   ├── VoiceHistoryView+Data.swift              # Dictation history data
│   │   │   ├── VoiceHistoryView.swift                   # Dictation history
│   │   │   └── VoiceTab.swift                           # Dictation page
│   │   ├── MainWindow.swift                             # Main window and sidebar
│   │   ├── MenuBarController.swift                      # Menu bar
│   │   └── OnboardingView.swift                         # First-run guide
│   ├── Shared/                                          # Shared by both sides
│   │   ├── AppConfig.swift                              # All settings and defaults
│   │   ├── DebugLog.swift                               # Logging
│   │   ├── DockIconController.swift                     # Light and dark Dock icon
│   │   ├── ModelStore.swift                             # Which models are here, which one fits
│   │   ├── OverlayPresenting.swift                      # Overlay interface
│   │   ├── Protocols.swift                              # Service interfaces
│   │   ├── SkyPalette.swift                             # Sky colours by time of day
│   │   ├── ThemeManager.swift                           # Interface colours
│   │   └── Types.swift                                  # Shared types
│   ├── zh-Hans.lproj/                                   # Chinese app name
│   │   └── InfoPlist.strings                            # Display name
│   ├── Info.plist                                       # App info
│   ├── VoiceBrother.entitlements                        # Entitlements
│   ├── VoiceBrother.entitlements.xml                    # Copy of the entitlements
│   └── VoiceBrotherApp.swift                            # App entry point
├── VoiceBrother.xcodeproj/                              # Xcode project
├── .gitignore                                           # Git ignore rules
├── AGENTS.md                                            # Developer guide
├── LICENSE                                              # License
├── project.yml                                          # Project definition
├── README.en.md                                         # English README
└── README.md                                            # Chinese README
```

</details>

---

## Install

You need a Mac with Apple Silicon, macOS 14 or later, and Xcode 26 or later. There is no prebuilt download yet, so you build it once yourself.

```bash
git clone https://github.com/Zane456/shuoba.git
cd shuoba

# Fetch dependencies
xcodebuild -resolvePackageDependencies -project VoiceBrother.xcodeproj \
  -scheme VoiceBrother -derivedDataPath build -skipPackagePluginValidation
bash scripts/patch-speech-swift.sh build

# Build
xcodebuild build -project VoiceBrother.xcodeproj -scheme VoiceBrother \
  -configuration Release -derivedDataPath build -skipPackagePluginValidation \
  CODE_SIGN_IDENTITY=- CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO

# Install and open
cp -R build/Build/Products/Release/VoiceBrother.app "/Applications/Voice Brother.app"
open "/Applications/Voice Brother.app"
```

If the build reports a missing Metal Toolchain, run `xcodebuild -downloadComponent MetalToolchain` and build again.

On first launch the app downloads its recognition model from Hugging Face. The default Fast model is about 680 MB. The setup guide then walks you through three permissions, and you can hold right Option and speak.

| Permission | Why it is needed |
| :--- | :--- |
| Accessibility | Detects the trigger key and inserts text at the cursor |
| Microphone | Records your voice |
| Screen Recording | Captures system audio for meetings. Skip it if you only want voice typing |

The project used to be called Voice Brother. The Xcode project and app file still use `VoiceBrother`, and the app shows up as 说吧.

---

<div align="center">

If it saves you some typing, a ⭐ is welcome.

Thanks to [Qwen3-ASR](https://github.com/QwenLM/Qwen3-ASR), [mlx-swift](https://github.com/ml-explore/mlx-swift) and [speech-swift](https://github.com/soniqo/speech-swift)

[𝕏](https://x.com/ZaneZaneZzZZ) · [Xiaohongshu](https://www.xiaohongshu.com/user/profile/Zz302179383) · [GitHub](https://github.com/Zane456)

[PolyForm Noncommercial 1.0.0](LICENSE) © [Zane456](https://github.com/Zane456), free for noncommercial use

</div>
