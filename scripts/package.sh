#!/bin/bash
# 打两个安装包到 dist/
#   Shuoba-<版本>.dmg       完整版，自带识别模型，装好就能用
#   Shuoba-<版本>-Lite.dmg  轻量版，不带识别模型，首次打开时选择
#
# 用法：bash scripts/package.sh [derivedDataPath]
# 签名：SIGN_IDENTITY="证书名" 可换证书，默认临时签名。固定用同一张证书，用户更新后才不用重新授权。
# 前提：本机 App 里下载过识别模型，并录过一次音（会下载分段用的小模型）。
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
BUILD="${1:-/tmp/shuoba-build}"   # 别放在用户目录下，依赖库会把编译路径写进程序
IDENTITY="${SIGN_IDENTITY:--}"
CACHE="$HOME/Library/Caches/qwen3-speech/models"
ASR="MoYoYoTech/Qwen3-ASR-1.7B-TermFT-MLX-8bit"
VAD="aufklarer/Silero-VAD-v5-CoreML"
# 每 7 天进一个次版本号，起点 2026-04-22。
DAYS=$(( ($(date +%s) - $(date -j -f %Y-%m-%d 2026-04-22 +%s)) / 86400 ))
VERSION="1.$((DAYS / 7)).$((DAYS % 7))"

for f in "$ASR/model.safetensors" "$VAD/silero_vad.mlmodelc/model.mil"; do
    [[ -f "$CACHE/$f" ]] || { echo "缺少模型文件 $CACHE/$f" >&2; exit 1; }
done

echo "==> 1/4 编译 $VERSION"
XCODE=(-project VoiceBrother.xcodeproj -scheme VoiceBrother -derivedDataPath "$BUILD" -skipPackagePluginValidation -quiet)
xcodebuild -resolvePackageDependencies "${XCODE[@]}"
bash scripts/patch-speech-swift.sh "$BUILD"
BUILT="$BUILD/Build/Products/Release/VoiceBrother.app"
[[ -d "$BUILT" ]] && rm -r "$BUILT"   # 旧产物留着，编译失败时会被误打包
# 末尾的系统注册步骤偶尔报错但产物完整，所以看产物不看退出码。
xcodebuild build "${XCODE[@]}" -configuration Release \
    CODE_SIGN_IDENTITY=- CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO || true
[[ -x "$BUILT/Contents/MacOS/VoiceBrother" ]] || { echo "编译失败" >&2; exit 1; }

# 调试信息里有本机路径，带着用户名。
strip -S -x "$BUILT/Contents/MacOS/VoiceBrother" 2>/dev/null

STAGE="$(mktemp -d)"; trap 'rm -r "$STAGE"' EXIT
mkdir -p dist

make_dmg() {  # 名称 模型…
    local name="$1"; shift
    local dir="$STAGE/$name" app="$STAGE/$name/Voice Brother.app"   # 文件名不能改，否则访达不显示「说吧」
    mkdir -p "$dir"
    ditto "$BUILT" "$app"
    for model in "$@"; do
        mkdir -p "$app/Contents/Resources/Models/$model"
        rsync -a --exclude .cache "$CACHE/$model/" "$app/Contents/Resources/Models/$model/"
    done
    plutil -replace CFBundleShortVersionString -string "$VERSION" "$app/Contents/Info.plist"
    plutil -replace CFBundleVersion -string "$VERSION" "$app/Contents/Info.plist"
    codesign --force --sign "$IDENTITY" --entitlements VoiceBrother/VoiceBrother.entitlements "$app"
    codesign --verify --deep --strict "$app"
    if grep -rqaF "$HOME" "$dir"; then echo "安装包里有本机用户名，已停止" >&2; exit 1; fi
    ln -s /Applications "$dir/应用程序"
    cp "$STAGE/安装说明.txt" "$dir/"
    hdiutil create -quiet -ov -volname "说吧" -srcfolder "$dir" -format ULFO "dist/$name.dmg"
}

cat > "$STAGE/安装说明.txt" <<'TXT'
说吧 安装说明

需要 Apple 芯片的 Mac（M1 或更新），macOS 14 或更新版本。

1. 把「说吧」拖到「应用程序」。

2. 打开「应用程序」里的说吧。系统会提示无法验证开发者，先点「完成」。

3. 打开「系统设置」→「隐私与安全性」，向下滚动，点说吧旁边的「仍要打开」，
   输入电脑密码。只有第一次需要这样做。

4. 按引导开启「辅助功能」和「麦克风」，然后按住右 Option 说话，松开后文字就会出现。
   「屏幕录制」只在录制会议声音时需要，可以以后再开。

卸载时把说吧从「应用程序」移到废纸篓。下载过的模型在
~/Library/Caches/qwen3-speech，可以一并删除。

识别模型 Qwen3-ASR-1.7B-TermFT 由 MoYoYoTech 基于阿里 Qwen3-ASR 训练，
使用 Apache 2.0 许可，全文见 https://www.apache.org/licenses/LICENSE-2.0
TXT

echo "==> 2/4 完整版"
make_dmg "Shuoba-$VERSION" "$ASR" "$VAD"
echo "==> 3/4 轻量版"
make_dmg "Shuoba-$VERSION-Lite" "$VAD"
echo "==> 4/4 完成"
ls -lh dist/Shuoba-"$VERSION"*.dmg
