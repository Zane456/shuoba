import Foundation
import Qwen3ASR

/// Thin wrapper around Qwen3ASRModel conforming to ASREngineProtocol.
/// The model is not thread-safe, so transcribe/unload are serialized here: a call
/// abandoned by the pipeline's timeout may still be running when the next one
/// starts, and stop() can unload mid-transcription.
final class QwenASREngine: ASREngineProtocol {
    private let model: Qwen3ASRModel
    private let lock = NSLock()
    /// Set at unload; a call still queued on the lock must not touch freed weights.
    private var unloaded = false

    init(model: Qwen3ASRModel) {
        self.model = model
    }

    func transcribe(audio: [Float], sampleRate: Int, language: String?, context: String?) -> String {
        lock.withLock {
            guard !unloaded else { return "" }
            return model.transcribe(
                audio: audio,
                sampleRate: sampleRate,
                language: language,
                // The default 448 cuts off a fast speaker's two minutes.
                maxTokens: max(448, audio.count / max(sampleRate, 1) * 8),
                context: context
            )
        }
    }

    func unload() {
        // Called on the main actor — never wait for a running transcribe there.
        DispatchQueue.global(qos: .utility).async { [self] in
            lock.withLock {
                unloaded = true
                model.unload()
            }
        }
    }
}
