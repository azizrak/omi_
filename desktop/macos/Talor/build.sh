#!/bin/bash
# Build on an Apple silicon Mac with Command Line Tools, CMake and Git.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
repo=$(git -C "$here" rev-parse --show-toplevel)
work=${TALOR_BUILD_DIR:-"$here/.build"}
out=${1:-"$work/Talor.app"}
mkdir -p "$work"
mkdir -p "$(dirname "$out")"
out=$(cd "$(dirname "$out")" && pwd)/$(basename "$out")
cd "$here"
case "$out" in *.app) ;; *) echo "Output must be a .app bundle" >&2; exit 1;; esac
fetch() {
    local dir=$1 url=$2 tag=$3 expected=$4
    if [[ ! -d "$dir/.git" ]]; then git clone --depth 1 --branch "$tag" "$url" "$dir"; fi
    [[ "$(git -C "$dir" rev-parse HEAD)" == "$expected" ]] || { echo "Unexpected revision in $dir" >&2; exit 1; }
}
fetch "$work/whisper" https://github.com/ggml-org/whisper.cpp.git v1.7.6 a8d002cfd879315632a579e73f0148d06959de36
fetch "$work/opus" https://github.com/xiph/opus.git v1.5.2 ddbe48383984d56acd9e1ab6a090c54ca6b735a6
fetch "$work/llama" https://github.com/ggml-org/llama.cpp.git b6800 0398752dd450dfabdd1b9e289f6364c2600f6ab5
model_sha=6a1a2eb6d15622bf3c96857206351ba97e1af16c30d7a74ee38970e434e9407e
model_url=https://huggingface.co/Qwen/Qwen2.5-1.5B-Instruct-GGUF/resolve/91cad51170dc346986eccefdc2dd33a9da36ead9/qwen2.5-1.5b-instruct-q4_k_m.gguf
if [[ ! -f "$work/summary.gguf" ]]; then
    curl -fL --retry 2 "$model_url" -o "$work/summary.gguf.part"
    echo "$model_sha  $work/summary.gguf.part" | shasum -a 256 -c -
    mv "$work/summary.gguf.part" "$work/summary.gguf"
fi
echo "$model_sha  $work/summary.gguf" | shasum -a 256 -c -
cmake -S "$here/Summary" -B "$work/summary-native" -DCMAKE_BUILD_TYPE=Release -DCMAKE_OSX_DEPLOYMENT_TARGET=14.0 -DLLAMA_SOURCE="$work/llama"
cmake --build "$work/summary-native" --target TalorSummary --parallel 6
cmake -S "$here/Native" -B "$work/native" -DCMAKE_BUILD_TYPE=Release -DCMAKE_OSX_DEPLOYMENT_TARGET=14.0 \
  -DWHISPER_SOURCE="$work/whisper" -DOPUS_SOURCE="$work/opus"
cmake --build "$work/native" --target TalorAudio --parallel 6
export MACOSX_DEPLOYMENT_TARGET=14.0
mkdir -p "$out/Contents/"{MacOS,Frameworks,Resources/Licenses} "$work/Talor.iconset"
cp "$work/summary-native/TalorSummary" "$out/Contents/MacOS/"
cp "$work/summary.gguf" "$out/Contents/Resources/"
cp "$work/llama/LICENSE" "$out/Contents/Resources/Licenses/llama.cpp.txt"
cp "$here/Qwen-model-LICENSE" "$out/Contents/Resources/Licenses/Qwen-model.txt"
cp "$here/Info.plist" "$out/Contents/"
cp "$work/native/libTalorAudio.dylib" "$out/Contents/Frameworks/"
cp "$repo/sdks/swift/Sources/omi-lib/Resources/ggml-tiny.en.bin" "$out/Contents/Resources/"
cp "$repo/LICENSE" "$out/Contents/Resources/Licenses/Omi.txt"
cp "$work/whisper/LICENSE" "$out/Contents/Resources/Licenses/whisper.cpp.txt"
cp "$work/opus/COPYING" "$out/Contents/Resources/Licenses/Opus.txt"
cp "$here/Whisper-model-LICENSE" "$out/Contents/Resources/Licenses/Whisper-model.txt"
swiftc -module-cache-path "$work/icon-cache" "$here/Icon.swift" -o "$work/icon-generator"
"$work/icon-generator" "$work/Talor.iconset"
iconutil -c icns "$work/Talor.iconset" -o "$out/Contents/Resources/Talor.icns"
swiftc -O -parse-as-library -target arm64-apple-macos14.0 -module-cache-path "$work/swift-cache" \
  -I Native -L "$work/native" -lTalorAudio -Xlinker -rpath -Xlinker @executable_path/../Frameworks \
  -module-name Talor Sources/*.swift -o "$work/talor-ui"
cp "$work/talor-ui" "$out/Contents/MacOS/Talor"
codesign --force --sign - "$out/Contents/MacOS/TalorSummary"
codesign --force --sign - "$out/Contents/Frameworks/libTalorAudio.dylib"
codesign --force --sign - "$out"
codesign --verify --deep --strict "$out"
echo "$out"
