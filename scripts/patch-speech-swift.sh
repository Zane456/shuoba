#!/bin/bash
# 给 SPM checkout 打补丁：
#   speech-swift       cache-fast-path、优先用 App 自带模型、不在 ~/.cache/huggingface 再存一份、进度按模型文件算
#   swift-huggingface  下载断线后接着下（原版从头下）、大文件显示进度（原版一直是 0）
#
# 为什么：原版 downloadWeights 每次都调 hub.snapshot()，模型已完整缓存时仍向
# HuggingFace 发 6+ 次 HEAD 请求验证 etag，国内网络下冷启动多等 5-30 秒。
# HF 的 .metadata 文件只在下载完整成功后写入，存在即证明缓存不是半成品。
#
# 用法：构建前调用（先 xcodebuild -resolvePackageDependencies 确保 checkout 存在）：
#   bash scripts/patch-speech-swift.sh [derivedDataPath]
# derivedDataPath 默认 build/.tmp-build。幂等：已打过直接跳过。
# 锚点找不到 = speech-swift 上游改了该文件 → 报错退出，需人工重新移植补丁。
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DERIVED="${1:-$PROJECT_ROOT/build/.tmp-build}"
TARGET="$DERIVED/SourcePackages/checkouts/speech-swift/Sources/AudioCommon/HuggingFaceDownloader.swift"

if [[ ! -f "$TARGET" ]]; then
    echo "ERROR: $TARGET 不存在——先跑 xcodebuild -resolvePackageDependencies" >&2
    exit 1
fi

# SPM 把 checkout 文件标记为只读
HUB="$DERIVED/SourcePackages/checkouts/swift-huggingface/Sources/HuggingFace/Hub/HubClient+Files.swift"
chmod u+w "$TARGET" "$HUB"

python3 - "$TARGET" "$HUB" <<'PYEOF'
import sys

path, hub_path = sys.argv[1:]
src = open(path).read()

anchor_fastpath = '''    ) async throws {
        var globs: [String] = ["config.json"]'''

fastpath = '''    ) async throws {
        // ── VoiceBrother local patch: cache fast-path ──────────────────
        // hub.snapshot() revalidates etags with 6+ HEAD requests even when
        // the model is fully cached — 5-30 s extra on slow networks. HF only
        // writes .metadata files after a complete committed download, so
        // their presence (plus config + weights) proves the cache is whole.
        // Models shipped inside the app are whole, and the app is read-only.
        if directory.path.hasPrefix(Bundle.main.bundlePath + "/")
            || isLocalCacheComplete(directory: directory, additionalFiles: additionalFiles) {
            progressHandler?(1.0)
            return
        }
        // ── end VoiceBrother local patch ────────────────────────────────
        var globs: [String] = ["config.json"]'''

anchor_helper = '''    // MARK: - Security Helpers (kept for backward compat + security tests)'''

helper = '''    // ── VoiceBrother local patch: cache fast-path helper ──────────────
    /// True when the local cache already holds a complete model snapshot:
    /// config.json + at least one .safetensors + every non-glob additional
    /// file + HF download metadata (written only after a verified download).
    public static func isLocalCacheComplete(directory: URL, additionalFiles: [String] = []) -> Bool {
        let fm = FileManager.default
        guard fm.fileExists(atPath: directory.appendingPathComponent("config.json").path) else { return false }
        guard weightsExist(in: directory) else { return false }
        for file in additionalFiles where !file.contains("*") {
            guard fm.fileExists(atPath: directory.appendingPathComponent(file).path) else { return false }
        }
        let metaDir = directory.appendingPathComponent(".cache/huggingface/download", isDirectory: true)
        guard let metas = try? fm.contentsOfDirectory(at: metaDir, includingPropertiesForKeys: nil),
              metas.contains(where: { $0.pathExtension == "metadata" }) else { return false }
        return true
    }
    // ── end VoiceBrother local patch ───────────────────────────────────

    // MARK: - Security Helpers (kept for backward compat + security tests)'''

anchor_bundled = '''    public static func getCacheDirectory(for modelId: String, cacheDirName: String = "qwen3-speech") throws -> URL {
'''

bundled = anchor_bundled + '''        // ── VoiceBrother local patch: models shipped inside the app ────
        if let own = Bundle.main.resourceURL?.appendingPathComponent("Models/" + modelId, isDirectory: true),
           FileManager.default.fileExists(atPath: own.appendingPathComponent("config.json").path) {
            return own
        }
        // ── end VoiceBrother local patch ────────────────────────────────
'''

# 第二份存在 ~/.cache/huggingface，App 里删除模型时腾不出空间。
anchor_nocache = "return HubApi(downloadBase: downloadBase)"
nocache = "return HubApi(downloadBase: downloadBase, cache: nil)"

anchor_resume = '''                (tempURL, response) = try await session.download(
                    for: baseRequest,
                    delegate: progress.map { DownloadProgressDelegate(progress: $0, resumeOffset: resumeOffset) }
                )
'''
resume = '''                _ = resumeOffset
                (tempURL, response) = try await downloadResuming(baseRequest, progress: progress)
'''
anchor_resume_helper = "// MARK: - Delete Operations\n"
resume_helper = '''// ── VoiceBrother local patch: resume interrupted downloads ─────────
#if !canImport(FoundationNetworking)
    private final class ResumeStore: @unchecked Sendable {
        static let shared = ResumeStore()
        private let lock = NSLock()
        private var data: [URL: Data] = [:]
        func take(_ url: URL) -> Data? { lock.withLock { data.removeValue(forKey: url) } }
        func put(_ value: Data, _ url: URL) { lock.withLock { data[url] = value } }
    }

    /// URLSession never sends `didWriteData` to an async download's delegate, so the
    /// original progress stays at 0 until the file is done. Watch the task instead.
    private final class TaskProgressDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
        private let progress: Progress
        private var observation: NSKeyValueObservation?

        init(_ progress: Progress) { self.progress = progress }

        func urlSession(_: URLSession, didCreateTask task: URLSessionTask) {
            observation = task.progress.observe(\\.fractionCompleted) { [progress] value, _ in
                // Never backwards after a resume. The last unit is left for the caller, which marks the file done.
                let done = min(Int64(value.fractionCompleted * Double(progress.totalUnitCount)), progress.totalUnitCount - 1)
                if done > progress.completedUnitCount { progress.completedUnitCount = done }
            }
        }
    }

    private extension HubClient {
        /// Picks up where a dropped connection left off: by itself for about 45 s,
        /// and on the next call for the same file while the app keeps running.
        func downloadResuming(_ request: URLRequest, progress: Progress?) async throws -> (URL, URLResponse) {
            guard let url = request.url else { throw URLError(.badURL) }
            var retries = 0
            while true {
                let delegate = progress.map { TaskProgressDelegate($0) }
                let saved = ResumeStore.shared.take(url)
                do {
                    guard let saved else { return try await session.download(for: request, delegate: delegate) }
                    let result = try await session.download(resumeFrom: saved, delegate: delegate)
                    if let http = result.1 as? HTTPURLResponse, (200 ..< 300).contains(http.statusCode) { return result }
                    // The signed CDN link expired: start over.
                    try? FileManager.default.removeItem(at: result.0)
                } catch {
                    let fresh = (error as NSError).userInfo[NSURLSessionDownloadTaskResumeData] as? Data
                    guard let data = fresh ?? saved else { throw error }
                    ResumeStore.shared.put(data, url)
                    guard retries < 5, !Task.isCancelled, !(error is CancellationError) else { throw error }
                    retries += 1
                    try await Task.sleep(nanoseconds: UInt64(retries) * 3_000_000_000)
                }
            }
        }
    }
#endif
// ── end VoiceBrother local patch ───────────────────────────────────

''' + anchor_resume_helper

# 原版每个文件权重相同，下到一半只显示 13%。先下小文件，进度只算模型本身。
anchor_progress = '''            try await hub.snapshot(from: repo, matching: globs) { progress in
'''
progress = '''            // VoiceBrother local patch: weights last, and only they count as progress
            let weights = globs.filter { $0.hasSuffix(".safetensors") }
            _ = try await hub.snapshot(from: repo, matching: globs.filter { !weights.contains($0) })
            try await hub.snapshot(from: repo, matching: weights) { progress in
'''

for name, marker, anchor, patched in [
    ("progress", "weights last, and only", anchor_progress, progress),
    ("no-second-copy", nocache, anchor_nocache, nocache),
    ("fast-path", "Bundle.main.bundlePath", anchor_fastpath, fastpath),
    ("helper", "func isLocalCacheComplete", anchor_helper, helper),
    ("bundled", "models shipped inside the app", anchor_bundled, bundled),
]:
    if marker in src:
        continue
    if src.count(anchor) != 1:
        sys.exit(f"ERROR: {name} 锚点匹配 {src.count(anchor)} 次（应为 1）——上游改了 HuggingFaceDownloader.swift，或打过旧版补丁。先删掉该 checkout 重新 resolve，仍失败再人工移植")
    src = src.replace(anchor, patched)
    print(f"patch-speech-swift: {name} 已写入")
open(path, "w").write(src)

hub = open(hub_path).read()
if "downloadResuming" not in hub:
    for anchor, patched in [(anchor_resume, resume), (anchor_resume_helper, resume_helper)]:
        if hub.count(anchor) != 1:
            sys.exit(f"ERROR: 续传锚点匹配 {hub.count(anchor)} 次（应为 1）——上游改了 HubClient+Files.swift，需人工重新移植")
        hub = hub.replace(anchor, patched)
    open(hub_path, "w").write(hub)
    print("patch-speech-swift: 续传 已写入")
print("patch-speech-swift: 完成")
PYEOF
