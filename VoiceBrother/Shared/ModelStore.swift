import Foundation

/// Which recognition models are on this Mac, and which one suits it.
enum ModelStore {
    /// Shipped inside the app. `scripts/patch-speech-swift.sh` makes speech-swift look here first.
    static func isBundled(_ model: ASRModel) -> Bool {
        guard model.isQwen, let resources = Bundle.main.resourceURL else { return false }
        return isComplete(resources.appendingPathComponent("Models/" + model.huggingFaceId))
    }

    static func isDownloaded(_ model: ASRModel) -> Bool {
        model.isQwen && isComplete(downloadDirectory(model))
    }

    /// Usable without a download.
    static func isInstalled(_ model: ASRModel) -> Bool {
        model.isApple || isBundled(model) || isDownloaded(model)
    }

    static func deleteDownload(_ model: ASRModel) throws {
        guard isDownloaded(model) else { return }
        try FileManager.default.removeItem(at: downloadDirectory(model))
    }

    /// speech-swift's own cache folder.
    private static func downloadDirectory(_ model: ASRModel) -> URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
            .appendingPathComponent("qwen3-speech/models/" + model.huggingFaceId)
    }

    /// The downloader puts each file in place only once it is whole.
    private static func isComplete(_ directory: URL) -> Bool {
        ["config.json", "model.safetensors", "vocab.json", "merges.txt", "tokenizer_config.json"].allSatisfy {
            FileManager.default.fileExists(atPath: directory.appendingPathComponent($0).path)
        }
    }

    // MARK: - Recommendation

    /// The best model this Mac has room for. `terms` takes about 2.5 GB of memory and
    /// disk, so it needs 16 GB of memory; a nearly full disk gets no download at all.
    static func recommended(memory: UInt64, freeSpace: Int64, hasFastModel: Bool) -> ASRModel {
        if memory >= 15_000_000_000, freeSpace >= 10_000_000_000 { return .terms }
        return hasFastModel || freeSpace >= 4_000_000_000 ? .small : .apple
    }

    static let recommendedHere: ASRModel = {
        let values = try? URL(fileURLWithPath: NSHomeDirectory())
            .resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return recommended(memory: ProcessInfo.processInfo.physicalMemory,
                           freeSpace: values?.volumeAvailableCapacityForImportantUsage ?? 0,
                           hasFastModel: isInstalled(.small))
    }()
}
