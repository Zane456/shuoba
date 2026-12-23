#!/bin/bash
# 给 SPM checkout 里的 speech-swift 打两个补丁：cache-fast-path、优先用 App 自带模型。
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
chmod u+w "$TARGET"

python3 - "$TARGET" <<'PYEOF'
import sys

path = sys.argv[1]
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

for name, marker, anchor, patched in [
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
print("patch-speech-swift: 完成")
PYEOF
