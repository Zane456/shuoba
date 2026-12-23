#!/bin/bash
# 单独编译文本后处理层并跑回归用例，几秒钟，不需要构建整个 App。
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$(mktemp -d)"; trap 'rm -r "$OUT"' EXIT
V="$ROOT/VoiceBrother/Backend/Voice"
echo 'struct ReplacementRule { var from: String; var to: String }' > "$OUT/rule.swift"
swiftc "$V"/{FillerRemover,ITNProcessor,TextProcessor,TechLexicon}.swift "$OUT/rule.swift" \
  "$ROOT/tests/text/main.swift" -o "$OUT/run"
"$OUT/run"
