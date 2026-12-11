#!/bin/bash
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
work=${TALOR_BUILD_DIR:-"$here/.build"}
repo=$(git -C "$here" rev-parse --show-toplevel)
cc "$here/Tests/encode.c" -I "$work/opus/include" "$work/native/opus/libopus.a" -o "$work/test-encode"
python3 -c 'import sys, wave
with wave.open(sys.argv[1]) as f:
    assert (f.getnchannels(), f.getsampwidth(), f.getframerate()) == (1, 2, 16000)
    sys.stdout.buffer.write(f.readframes(f.getnframes()))' "$work/whisper/samples/jfk.wav" | "$work/test-encode" > "$work/test-audio.bin"
swiftc -parse-as-library -target arm64-apple-macos14.0 -module-cache-path "$work/test-swift-cache" -I "$here/Native" -L "$work/native" \
  -lTalorAudio -Xlinker -rpath -Xlinker "$work/native" "$here/Sources/AudioInput.swift" \
  "$here/Sources/Transcription.swift" "$here/Sources/LocalSummary.swift" "$here/Tests/Pipeline.swift" -o "$work/test-pipeline"
"$work/test-pipeline" "$repo/sdks/swift/Sources/omi-lib/Resources/ggml-tiny.en.bin" "$work/test-audio.bin" "$work/summary-native/TalorSummary" "$work/summary.gguf"
