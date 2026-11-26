#!/usr/bin/env bash
# Downloads the on-device voice-ID pieces used to make "Hey Jarvis" respond only
# to your voice (both free, open source, Apache-2.0):
#   - sherpa-onnx shared library (C API) + its bundled onnxruntime
#   - CAM++ speaker-embedding model (English, VoxCeleb)
# Everything lands in ./vendor (gitignored). Run once: make voiceid
set -euo pipefail

SHERPA_VERSION="2.0.3"
LIB_ARCHIVE="sherpa-onnx-v${SHERPA_VERSION}-osx-arm64-shared-no-tts-lib.tar.bz2"
LIB_URL="https://github.com/k2-fsa/sherpa-onnx/releases/download/v${SHERPA_VERSION}/${LIB_ARCHIVE}"
HEADER_URL="https://raw.githubusercontent.com/k2-fsa/sherpa-onnx/v${SHERPA_VERSION}/sherpa-onnx/c-api/c-api.h"
MODEL="3dspeaker_speech_campplus_sv_en_voxceleb_16k.onnx"
MODEL_URL="https://github.com/k2-fsa/sherpa-onnx/releases/download/speaker-recongition-models/${MODEL}"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VENDOR="$ROOT/vendor"
mkdir -p "$VENDOR/sherpa" "$VENDOR/models"

if [ ! -f "$VENDOR/sherpa/include/sherpa-onnx/c-api/c-api.h" ]; then
  TMP="$(mktemp -d)"
  trap 'rm -rf "$TMP"' EXIT
  echo "Downloading sherpa-onnx v${SHERPA_VERSION} (arm64)…"
  curl -fL --progress-bar -o "$TMP/lib.tar.bz2" "$LIB_URL"
  mkdir -p "$TMP/x"
  tar -xjf "$TMP/lib.tar.bz2" -C "$TMP/x"
  SRC="$(find "$TMP/x" -maxdepth 1 -mindepth 1 -type d | head -1)"
  rm -rf "$VENDOR/sherpa"
  mkdir -p "$VENDOR/sherpa"
  cp -R "$SRC/lib" "$VENDOR/sherpa/"
  mkdir -p "$VENDOR/sherpa/include/sherpa-onnx/c-api"
  curl -fsSL -o "$VENDOR/sherpa/include/sherpa-onnx/c-api/c-api.h" "$HEADER_URL"
fi

if [ ! -f "$VENDOR/models/$MODEL" ]; then
  echo "Downloading voice-ID model ($MODEL, ~28 MB)…"
  curl -fL --progress-bar -o "$VENDOR/models/$MODEL.part" "$MODEL_URL"
  mv "$VENDOR/models/$MODEL.part" "$VENDOR/models/$MODEL"
fi

echo "Voice ID ready in $VENDOR"
