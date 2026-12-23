import Accelerate
import AVFoundation
import CoreGraphics
import CoreMedia
import CoreVideo
import Foundation
import ScreenCaptureKit
import SpeechVAD

/// Owns the meeting capture + segmentation loop: mic engine, ScreenCaptureKit
/// system-audio/screen stream, mixing, resampling and VAD cut-point detection.
/// Split out of `MeetingService` (phase B).
///
/// The facade owns the meeting lifecycle (@Published state, `asrEngine`/`vadModel`,
/// `audioEngine`/`scStream`/`screenRecorder`, `pendingTranscriptionTask`); this
/// loop drives them through the weak `service` back-reference so `runRecording`
/// is a line-for-line move of the original with `self.` → `service.`. The
/// SCStreamOutput conformance stays on the facade, so the audio stream output is
/// still registered against `service`.
@MainActor
final class MeetingRecordingLoop {

    private let audioBuffer: AudioChunkBuffer
    private let recordingFlag: ThreadSafeFlag
    private let audioLevelTracker: AudioLevelTracker
    private let writer: MeetingTranscriptWriter
    private let transcriber: MeetingSegmentTranscriber
    private let configManager: ConfigManager
    /// Format the running mic tap was installed with.
    private var micFormat: AVAudioFormat?
    weak var service: MeetingService?

    init(audioBuffer: AudioChunkBuffer,
         recordingFlag: ThreadSafeFlag,
         audioLevelTracker: AudioLevelTracker,
         writer: MeetingTranscriptWriter,
         transcriber: MeetingSegmentTranscriber,
         configManager: ConfigManager) {
        self.audioBuffer = audioBuffer
        self.recordingFlag = recordingFlag
        self.audioLevelTracker = audioLevelTracker
        self.writer = writer
        self.transcriber = transcriber
        self.configManager = configManager
    }

    /// Thread-safe getter for isRecording (shares the facade's flag instance).
    private var isRecording: Bool {
        get { recordingFlag.value }
        set { recordingFlag.value = newValue }
    }

    // MARK: - Recording Loop

    func runRecording() async throws {
        guard let service = service else { return }
        isRecording = true
        audioBuffer.clearAll()

        try startMicrophone()
        // The engine stops itself when the input device changes (headset plugged
        // in, a call ending). Without a rebuild the rest of the meeting has no mic.
        let micObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: nil, queue: .main
        ) { [weak self] note in
            let changed = note.object as? AVAudioEngine
            Task { @MainActor in
                guard let self, let service = self.service, self.isRecording,
                      let changed, changed === service.audioEngine, let format = self.micFormat,
                      AudioEngineController.needsRebuild(changed, tappedWith: format) else { return }
                self.restartMicrophone()
            }
        }
        defer { NotificationCenter.default.removeObserver(micObserver) }

        // Snapshot the screen-recording preference once for this meeting — the
        // UI toggle is disabled while a meeting runs, so this can't change.
        let screenRecordingEnabled = configManager.meetingScreenRecording

        // Start system audio capture via ScreenCaptureKit. If this fails (e.g. user
        // didn't grant screen recording permission) we record mic-only and surface
        // that fact in the markdown header so the user isn't surprised later.
        // When screen recording is on, the same SCStream also emits video frames
        // into a MeetingScreenRecorder.
        var systemAudioCaptured = false
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
            guard let display = content.displays.first else {
                throw NSError(domain: "MeetingService", code: 1, userInfo: [
                    NSLocalizedDescriptionKey: "未找到显示器"
                ])
            }

            let filter = SCContentFilter(display: display, excludingWindows: [])
            let config = SCStreamConfiguration()
            config.capturesAudio = true
            config.excludesCurrentProcessAudio = true
            config.sampleRate = Int(MeetingService.sckSampleRate)
            config.channelCount = 1

            // Screen recording: configure the same stream to also emit video,
            // downscaled to ≤1080p at 10fps to keep the .mov archive small.
            if screenRecordingEnabled, let videoPath = writer.videoFilePath {
                let quality = configManager.meetingVideoQuality
                // Capture at the display's native pixel resolution (not its
                // point size) so Retina screens aren't softened before the
                // quality tier even applies its height cap.
                let mode = CGDisplayCopyDisplayMode(display.displayID)
                let nativeW = mode?.pixelWidth ?? display.width
                let nativeH = mode?.pixelHeight ?? display.height
                let videoSize = Self.screenRecordingSize(
                    pixelWidth: nativeW,
                    pixelHeight: nativeH,
                    quality: quality
                )
                config.width = Int(videoSize.width)
                config.height = Int(videoSize.height)
                config.minimumFrameInterval = CMTime(value: 1, timescale: 24)
                config.pixelFormat = kCVPixelFormatType_32BGRA
                let recorder = MeetingScreenRecorder(outputURL: URL(fileURLWithPath: videoPath))
                recorder.onFailure = { [weak service] message in
                    Task { @MainActor in service?.warnDuringMeeting(message) }
                }
                recorder.start(displaySize: videoSize, bitrate: quality.bitrate)
                service.screenRecorder = recorder
            }

            let stream = SCStream(filter: filter, configuration: config, delegate: service)
            try stream.addStreamOutput(service, type: .audio, sampleHandlerQueue: DispatchQueue(label: "sysaudio"))
            if let recorder = service.screenRecorder {
                try stream.addStreamOutput(recorder, type: .screen, sampleHandlerQueue: recorder.outputQueue)
            }
            try await stream.startCapture()
            service.scStream = stream
            systemAudioCaptured = true
        } catch {
            NSLog("%@", "[MeetingService] System audio capture failed: \(error). Continuing with microphone only.")
            // The stream never started — discard the recorder so its empty
            // .mov file doesn't linger.
            service.screenRecorder?.cancel()
            service.screenRecorder = nil
        }

        if !systemAudioCaptured {
            service.warnDuringMeeting("未采集到系统声音，请检查屏幕录制权限")
            if screenRecordingEnabled {
                writer.writeToFile("> ⚠️ 系统音频与屏幕录制未能启用（可能未授予屏幕录制权限），本次录制仅采集麦克风。\n\n")
            } else {
                writer.writeToFile("> ⚠️ 系统音频未能采集（可能未授予屏幕录制权限），本次录制仅采集麦克风。\n\n")
            }
        }
        DebugLog.write("[MeetingService] System audio capture started=\(systemAudioCaptured), screenRecording=\(screenRecordingEnabled)")

        // Main recording loop
        // Pre-allocate for vadForceCut duration to avoid repeated resizing
        let reserveCapacity = Int(MeetingService.vadForceCut * MeetingService.sampleRate)
        var accumulated: [Float] = []
        accumulated.reserveCapacity(reserveCapacity)
        var segmentStartTime = Date()

        var mixer = MeetingMixer()
        while isRecording {
            try await Task.sleep(nanoseconds: 500_000_000) // 0.5 second (reduced from 1s)

            // Collect buffered audio
            let (currentMic, currentSys) = audioBuffer.swapAll()

            // Diagnostic: per-window capture levels — reveals whether the mic
            // or the system-audio path is silent. Remove once the capture
            // problem is diagnosed and fixed.
            let micSamples = currentMic.reduce(0) { $0 + $1.count }
            let sysSamples = currentSys.reduce(0) { $0 + $1.count }
            let micRMS = Self.rmsOfChunks(currentMic)
            let sysRMS = Self.rmsOfChunks(currentSys)
            DebugLog.write("[MeetingService] window mic[chunks=\(currentMic.count) samples=\(micSamples) RMS=\(String(format: "%.5f", micRMS))] sys[chunks=\(currentSys.count) samples=\(sysSamples) RMS=\(String(format: "%.5f", sysRMS))]")

            // Mix audio
            let mixed = mixer.mix(mic: currentMic, system: currentSys)
            if !mixed.isEmpty {
                accumulated.append(contentsOf: mixed)
                // Stream the same mixed samples to the WAV file. Doing it here
                // means the archive audio is always exactly what ASR heard —
                // if the user later replays the recording and something was
                // misrecognised they can hear exactly what the mic picked up.
                writer.appendAudioSamples(mixed)
                // The screen recording reuses this exact mix as its audio track.
                service.screenRecorder?.appendAudio(mixed)
            }

            let duration = Double(accumulated.count) / MeetingService.sampleRate

            if duration >= MeetingService.vadMinAccumulate {
                let cutPoint = await findCutPoint(in: accumulated)

                if cutPoint != nil || duration >= MeetingService.vadForceCut {
                    let rawCut = cutPoint ?? accumulated.count
                    let actualCut = max(0, min(rawCut, accumulated.count))
                    let overlapSamples = Int(MeetingService.vadOverlap * MeetingService.sampleRate)
                    let segment = Array(accumulated.prefix(actualCut))

                    // Use removeFirst instead of dropFirst+Array to avoid creating a second full copy
                    let removeCount = max(0, min(actualCut - overlapSamples, accumulated.count))
                    accumulated.removeFirst(removeCount)

                    // Transcribe segment
                    transcriber.transcribeSegment(segment, timestamp: segmentStartTime)
                    segmentStartTime = Date()
                }
            }
        }

        let (lastMic, lastSystem) = audioBuffer.swapAll()
        let rest = mixer.mix(mic: lastMic, system: lastSystem, flush: true)
        if !rest.isEmpty {
            accumulated.append(contentsOf: rest)
            writer.appendAudioSamples(rest)
            service.screenRecorder?.appendAudio(rest)
        }
        DebugLog.write("[MeetingService] mic muted as speaker echo for \(mixer.mutedTicks) ticks (0.5s each)")

        // Process remaining audio
        if accumulated.count > Int(MeetingService.sampleRate) {
            transcriber.transcribeSegment(accumulated, timestamp: segmentStartTime)
        }
        accumulated = [] // Release memory immediately

        // Wait for any in-flight transcription to complete
        await service.pendingTranscriptionTask?.value
        service.pendingTranscriptionTask = nil

        // Stop captures
        if let micEngine = service.audioEngine {
            micEngine.stop()
            micEngine.inputNode.removeTap(onBus: 0)
        }
        service.audioEngine = nil

        if let stream = service.scStream {
            try? await stream.stopCapture()
            service.scStream = nil
        }

        // Skip persisting the meeting at all if no speech was captured —
        // user toggled record then walked away from the mic, no point
        // saving an empty header-only markdown or running the summary LLM.
        // A screen recording is content of its own, so it keeps the files.
        let isEmptyMeeting = writer.transcribedSegmentCount == 0
        let discardFiles = isEmptyMeeting && service.screenRecorder == nil

        // Await the recorder so the .mov is fully flushed.
        if let recorder = service.screenRecorder {
            _ = await recorder.finish()
            service.screenRecorder = nil
        }

        // Close the audio file before touching the filesystem — releases the
        // handle so we can delete it cleanly if the meeting was empty.
        writer.audioFile = nil

        if discardFiles, let path = writer.markdownFilePath {
            try? FileManager.default.removeItem(atPath: path)
            if let audioPath = writer.audioFilePath {
                try? FileManager.default.removeItem(atPath: audioPath)
            }
            writer.audioFilePath = nil
            NSLog("%@", "[MeetingService] Discarded empty meeting (no transcribed segments).")
            writer.markdownFilePath = nil
        } else {
            writer.finalizeMarkdown(startTime: service.startTime)
            // A meeting with content just completed — History tab opens on
            // the meeting segment next.
            configManager.lastHistoryKind = "meeting"
            NotificationCenter.default.post(name: .meetingFilesDidChange, object: nil)
        }

        // Unload the meeting's own ASR model — meetings own this instance
        // (it is not shared with voice input) and free it between meetings so
        // it occupies no memory while idle.
        service.asrEngine?.unload()
        service.asrEngine = nil
        service.vadModel = nil

        // Recording + file finalization are done. Re-enable voice input and
        // return to .idle NOW so the user can start the next meeting the
        // instant they want — LLM summarization is a slow network call and
        // must not sit on the critical path between meetings (a double-Command
        // during summarization used to be silently swallowed).
        service.voiceService?.setMeetingActive(false)
        service.state = .idle

        // Auto-summarize in a detached background task. `processingMarkdownPath`
        // stays set so the History tab keeps the "生成中" badge on this file
        // until the summary lands; the detached task clears it when done —
        // but only if a newer meeting hasn't since claimed the badge.
        if !isEmptyMeeting, configManager.meetingLLMEnabled,
           let path = writer.markdownFilePath {
            service.summarize(path: path)
        } else {
            service.processingMarkdownPath = nil
        }
    }

    // MARK: - Microphone

    private func restartMicrophone(attempt: Int = 1) {
        guard let service, isRecording else { return }
        if let old = service.audioEngine {
            old.stop()
            old.inputNode.removeTap(onBus: 0)
            service.audioEngine = nil
        }
        do {
            try startMicrophone()
            DebugLog.warn("[MeetingService] Mic engine rebuilt after input device change")
        } catch {
            DebugLog.error("[MeetingService] Mic rebuild attempt \(attempt) failed: \(error)")
            guard attempt < 5 else {
                writer.writeToFile("\n\n> ⚠️ 录音设备切换后麦克风未能恢复，此后仅录到系统音频。\n\n")
                service.warnDuringMeeting("麦克风已断开，会议仅录系统音频")
                return
            }
            // The new device needs a moment before it reports a valid format.
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                self?.restartMicrophone(attempt: attempt + 1)
            }
        }
    }

    private func startMicrophone() throws {
        guard let service else { return }
        let micEngine = AVAudioEngine()
        let inputNode = micEngine.inputNode
        let micFormat = AudioEngineController.configureInput(of: micEngine, unlessHeadsetInUse: true)
        self.micFormat = micFormat
        // 0 Hz = no input device; building a converter from it would trap.
        guard micFormat.sampleRate > 0, micFormat.channelCount > 0 else {
            throw NSError(domain: "MeetingService", code: 2, userInfo: [
                NSLocalizedDescriptionKey: "没有可用的麦克风"
            ])
        }
        let targetFormat = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: MeetingService.sampleRate,
            channels: 1,
            interleaved: false
        )!

        // 某些场景（如微信通话）系统会把输入切到 VPIO 多通道模式，这种格式无标准
        // channel layout，AVAudioConverter 无法降混（会输出全 0）。转换器只做采样率
        // 转换，tap 里手动取最响的一路（同 AudioEngineController）。麦克风增益由下游 mixAudio 的 RMS 归一化处理。
        let micMonoFormat = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: micFormat.sampleRate,
            channels: 1,
            interleaved: false
        )!
        let micConverter = AVAudioConverter(from: micMonoFormat, to: targetFormat)!

        var lockedChannel: Int?  // tap thread only
        inputNode.installTap(onBus: 0, bufferSize: 4096, format: micFormat) { [weak self] buffer, _ in
            guard let self = self, self.isRecording else { return }

            let levels = AudioEngineController.channelLevels(buffer)
            let loudest = levels.indices.max { levels[$0] < levels[$1] } ?? 0
            let channel = lockedChannel ?? loudest
            if lockedChannel == nil, let level = levels.max(), level > 0.0005 { lockedChannel = loudest }

            // Compute RMS audio level for waveform animation
            if let rawChannel = buffer.floatChannelData?[channel] {
                let frameLength = Int(buffer.frameLength)
                var sum: Float = 0
                for i in 0..<frameLength {
                    sum += rawChannel[i] * rawChannel[i]
                }
                let rms = sqrtf(sum / Float(max(frameLength, 1)))
                // Same window as VoiceService — raw mic level without VPIO/AGC.
                let level = self.audioLevelTracker.setMic(MeetingService.waveformLevel(rms: rms))
                DispatchQueue.main.async {
                    self.service?.overlay.updateAudioLevel(level)
                }
            }

            guard buffer.frameLength > 0, let srcChannel = buffer.floatChannelData?[channel] else { return }
            guard let monoBuffer = AVAudioPCMBuffer(
                pcmFormat: micMonoFormat,
                frameCapacity: buffer.frameLength
            ) else { return }
            monoBuffer.frameLength = buffer.frameLength
            memcpy(monoBuffer.floatChannelData![0], srcChannel,
                   Int(buffer.frameLength) * MemoryLayout<Float>.size)

            let frameCount = AVAudioFrameCount(Double(buffer.frameLength) * MeetingService.sampleRate / micFormat.sampleRate) + 64
            guard let converted = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: frameCount) else { return }

            var error: NSError?
            var supplied = false  // each buffer once — see AudioEngineController
            let status = micConverter.convert(to: converted, error: &error) { _, outStatus in
                guard !supplied else { outStatus.pointee = .noDataNow; return nil }
                supplied = true
                outStatus.pointee = .haveData
                return monoBuffer
            }
            guard status != .error else { return }

            if let channelData = converted.floatChannelData {
                let samples = Array(UnsafeBufferPointer(
                    start: channelData[0],
                    count: Int(converted.frameLength)
                ))
                self.audioBuffer.appendMic(samples)
            }
        }

        service.audioEngine = micEngine
        try micEngine.start()
        DebugLog.write("[MeetingService] Mic engine started: outputFormat=\(micFormat.sampleRate)Hz/\(micFormat.channelCount)ch, inputFormat=\(inputNode.inputFormat(forBus: 0).sampleRate)Hz/\(inputNode.inputFormat(forBus: 0).channelCount)ch, voiceProcessing=\(inputNode.isVoiceProcessingEnabled)")
    }

    // MARK: - Diagnostics

    /// Diagnostic helper: RMS across a list of audio chunks. Returns 0 when empty.
    static func rmsOfChunks(_ chunks: [[Float]]) -> Float {
        var sum: Float = 0
        var count = 0
        for chunk in chunks {
            for s in chunk { sum += s * s }
            count += chunk.count
        }
        return count > 0 ? (sum / Float(count)).squareRoot() : 0
    }

    // MARK: - Screen Recording

    /// Pixel size for the screen-recording video: the display's native pixel
    /// aspect ratio, with height capped per the chosen quality tier (a `nil`
    /// cap means native resolution). Both dimensions are rounded to even
    /// numbers (H.264 requires even width/height).
    private static func screenRecordingSize(pixelWidth: Int, pixelHeight: Int,
                                            quality: MeetingVideoQuality) -> CGSize {
        guard pixelWidth > 0, pixelHeight > 0 else {
            return CGSize(width: 1920, height: 1080)
        }
        let aspect = Double(pixelWidth) / Double(pixelHeight)
        var h = pixelHeight
        if let cap = quality.maxHeight { h = min(h, cap) }
        var w = Int((Double(h) * aspect).rounded())
        if w % 2 != 0 { w += 1 }
        if h % 2 != 0 { h += 1 }
        return CGSize(width: w, height: h)
    }

    // MARK: - VAD Segmentation

    private func findCutPoint(in audio: [Float]) async -> Int? {
        guard let vad = service?.vadModel else { return nil }

        let sampleRateInt = Int(MeetingService.sampleRate)
        // 20–40s of audio every 0.5s: too heavy for the main thread. The loop
        // awaits it, so the (non-thread-safe) VAD is still used by one caller at a time.
        let segments = await Task.detached(priority: .userInitiated) {
            vad.detectSpeech(audio: audio, sampleRate: sampleRateInt)
        }.value

        if segments.isEmpty {
            return audio.count
        }

        let sampleRateFloat = Float(MeetingService.sampleRate)
        let silenceSamples = Int(Float(MeetingService.vadSilenceThreshold) * sampleRateFloat)
        let audioCount = audio.count

        for i in 0..<(segments.count - 1) {
            // Clamp to valid sample range — VAD timestamps can occasionally exceed
            // the audio length, and an out-of-range cut would crash removeFirst().
            let rawGapStart = Int(segments[i].endTime * sampleRateFloat)
            let rawGapEnd = Int(segments[i + 1].startTime * sampleRateFloat)
            let gapStart = max(0, min(rawGapStart, audioCount))
            let gapEnd = max(gapStart, min(rawGapEnd, audioCount))
            if (gapEnd - gapStart) >= silenceSamples {
                return min((gapStart + gapEnd) / 2, audioCount)
            }
        }

        return nil
    }
}
