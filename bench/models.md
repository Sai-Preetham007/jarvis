# W4 speech-model compatibility (Phase 0)

Recorded 2026-11-30 on an Apple M4 Mac, macOS 27.2.1, CPython 3.13.7. Model files and audio stay local (`bench/models/`, `bench/audio/`, both git-ignored); only configs, hashes and results are committed.

**This is a compatibility check, not an accuracy benchmark.** Accuracy, latency, RAM and CPU are W5 and W6.

## Decision

**Chosen sherpa-onnx version: 2.0.3.** Every candidate loads and runs on it, in both the Python wheel and the C library, so no older or newer version is needed.

| Why 2.0.3 | Evidence |
|---|---|
| It's the version the Mac app already ships (CAM++ voice ID), so the Mac needs no engine upgrade | `scripts/fetch-voiceid.sh`: `SHERPA_VERSION="2.0.3"` |
| It's the latest release, published 2026-11-22 | PyPI `sherpa-onnx` JSON: latest = 2.0.3 |
| CPython 3.13 wheels exist for macOS ARM64 and Windows x86-64, plus native Windows ARM64 | see "Python wheels" below |
| It supports all 5 candidates, including Nemotron (models from 2026-04) | every candidate loads and decodes on 2.0.3, in C and Python |
| The Python wheel and the C library come from the same source commit | both report `2.0.3` / git `38016c6e` |
| Both bundle the same ONNX Runtime release | both bundle ONNX Runtime **1.28.2** |

The rule was "start with 2.0.3; if it doesn't support every viable candidate, pick the lowest version that does." 2.0.3 supports them all.

## Compatibility table

| Candidate | Mode | Runs on 2.0.3 (C and Python) | C ↔ Python, 3 reference clips | Licence for distribution | **W4 outcome** |
|---|---|---|---|---|---|
| Streaming Zipformer EN 20M (INT8) | streaming transducer | ✔ | **identical** with matched engine binaries; with the official release C library, identical text on all 3 clips but **one token timestamp 40 ms apart** on clip 3 (traced to the ONNX Runtime build; see Evidence) | Apache-2.0 | **COMPATIBLE** |
| NeMo FastConformer CTC 80 ms (INT8) | **streaming** CTC (streaming archive chosen) | ✔ | **identical** (config, PCM, text, tokens, timestamps) | **Unresolved:** governed by the **NGC Terms of Use**, which couldn't be read to confirm redistribution rights | **EXCLUDED (licence unresolved)**: technically compatible; can be re-admitted if the licence is cleared, or by using a CC-BY-4.0 export (see Licences) |
| Nemotron speech streaming EN 0.6B, 160 ms (INT8) | streaming transducer | ✔ | **identical** | NVIDIA Open Model License: redistribution permitted with a notice (verbatim legal review still pending) | **COMPATIBLE** |
| KWS Zipformer GigaSpeech 3.3M (INT8), "Hey Jarvis" | streaming keyword spotting | ✔ | **identical**: detects `HEY_JARVIS` in clip 1 only, no false detections in clips 2–3 | Apache-2.0 weights; **training-data caveat** (GigaSpeech access terms) | **COMPATIBLE**: clear the data caveat before shipping |
| Silero VAD | frame-level VAD (not ASR) | ✔ | **identical** speech segments | MIT | **COMPATIBLE** |

No candidate is "REQUIRES VERSION X": all of them run on 2.0.3.

## Candidate details

Archives come from the sherpa-onnx GitHub releases. The SHA-256 values are of the archives as downloaded on 2026-11-30, and are pinned in `bench/tools/fetch_models.sh`. "Size used" means the files the configs load.

### Streaming Zipformer EN 20M
- **Archive:** `https://github.com/k2-fsa/sherpa-onnx/releases/download/asr-models/sherpa-onnx-streaming-zipformer-en-20M-2023-02-17.tar.bz2`
  - SHA-256 `9c559283e8498d3fe95913c79ca1cb454bb26281ac2b102b41306c7d752765d9`
  - 127.9 MB compressed
- **Files used (INT8):** `encoder-epoch-99-avg-1.int8.onnx` (42.8 MB), `decoder-epoch-99-avg-1.int8.onnx` (0.5 MB), `joiner-epoch-99-avg-1.int8.onnx` (0.3 MB), `tokens.txt`. **Size used: about 43.6 MB.**
- **INT8:** yes. The archive also contains FP32 files (about 92 MB).
- **Audio:** 16 kHz, 80-dim fbank. It's a streaming transducer (sherpa-onnx `OnlineRecognizer`).
- **Provenance:** exported from `desh2608/icefall-asr-librispeech-pruned-transducer-stateless7-streaming-small` (icefall PR 903), trained on LibriSpeech.

### NeMo FastConformer streaming CTC, 80 ms
- **Archive:** `https://github.com/k2-fsa/sherpa-onnx/releases/download/asr-models/sherpa-onnx-nemo-streaming-fast-conformer-ctc-en-80ms-int8.tar.bz2`
  - SHA-256 `479759fbd5c69c909e7175d7773105a1bfabf82fa533de68c546c89d85f234e8`
  - 99.5 MB compressed
- **Files used:** `model.int8.onnx` (132.0 MB), `tokens.txt`. **Size used: 132.0 MB.**
- **Streaming or not:** **streaming** (cache-aware FastConformer with 80 ms look-ahead), via the `OnlineRecognizer` NeMo-CTC path. Sibling archives exist for 480 ms and 1040 ms, and as FP32.
- **INT8:** yes.
- **Audio:** 16 kHz, 80-dim.
- **Provenance:** sherpa-onnx's `export-nemo-fast-conformer-hybrid-transducer-ctc` workflow (`scripts/nemo/fast-conformer-hybrid-transducer-ctc/export-onnx-ctc.py`) loads `stt_en_fastconformer_hybrid_large_streaming_80ms` from NVIDIA NGC.

### Nemotron speech streaming EN 0.6B, 160 ms chunk
- **Archive:** `https://github.com/k2-fsa/sherpa-onnx/releases/download/asr-models/sherpa-onnx-nemotron-speech-streaming-en-0.6b-160ms-int8-2026-04-25.tar.bz2`
  - SHA-256 `0ae73a41cd51599dc7cac9ac083d9d35de53d762ca45923505fde47a3751814b`
  - 463.9 MB compressed
- **Files used:** `encoder.int8.onnx` (652.9 MB), `decoder.int8.onnx` (7.3 MB), `joiner.int8.onnx` (1.7 MB), `tokens.txt`. **Size used: about 662 MB.**
- **Streaming:** yes, a streaming transducer that sherpa-onnx detects from the model metadata (configured as a transducer). Variants exist at 80/560/1120 ms chunks (2026-04-25) and an earlier 2026-01-14 build.
- **INT8:** yes (INT8-only archive).
- **Audio:** 16 kHz.
- **Provenance:** the archive README says it's from `https://huggingface.co/nvidia/nemotron-speech-streaming-en-0.6b`, exported by `scripts/nemo/nemotron-speech-streaming-en-0.6b/export_onnx.py`.
- **Note for W5:** the files alone exceed the planned 600 MB peak-RAM bar, so W5 will show whether this model can fit an 8 GB laptop at all.

### Keyword spotting: Zipformer GigaSpeech 3.3M ("Hey Jarvis")
- **Archive:** `https://github.com/k2-fsa/sherpa-onnx/releases/download/kws-models/sherpa-onnx-kws-zipformer-gigaspeech-3.3M-2024-01-01.tar.bz2`
  - SHA-256 `f170013b4716e41b62b9bfd809687c207cef798ef9bc6534d524e17af9b6561a`
  - 17.6 MB compressed
- **Files used (INT8):** `encoder-…-chunk-16-left-64.int8.onnx` (4.8 MB), `decoder-….int8.onnx` (0.3 MB), `joiner-….int8.onnx` (0.2 MB), `tokens.txt`, and the keyword file `bench/configs/keywords-hey-jarvis.txt`. **Size used: about 5.3 MB.** `bpe.model` (0.2 MB) is needed only to tokenise new keywords.
- **Streaming:** yes (`KeywordSpotter`).
- **INT8:** yes; FP32 files are included too.
- **Audio:** 16 kHz.
- **Keyword:** "HEY JARVIS" → BPE pieces `▁HE Y ▁JA R VI S`, all present in `tokens.txt`. Tokenised with sentencepiece and `bpe.model`. (sherpa-onnx's own `text2token` needs `pypinyin` even for English, so it was skipped.)
- **Provenance:** `pkufool/keyword-spotting-models` v0.1, a zipformer trained with icefall (PR 1428) on GigaSpeech XL (10,000 h).
- **Fallback:** a newer bilingual `sherpa-onnx-kws-zipformer-zh-en-3M-2025-12-20` exists, but wasn't part of the frozen candidates.

### Silero VAD
- **Asset:** `https://github.com/k2-fsa/sherpa-onnx/releases/download/asr-models/silero_vad.onnx`
  - SHA-256 `9e2449e1087496d8d4caba907f23e0bd3f78d91fa552479bb9c23ac09cbb1fd6`
  - 0.64 MB
- **Mode:** frame-level, 512-sample windows at 16 kHz.
- **Variants:** an INT8 `silero_vad.int8.onnx` (0.21 MB) exists but wasn't tested; FP32 is the reference. The asset doesn't state which Silero release it is (the sherpa-onnx asset was updated 2025-07-11).

## Python wheels (CPython 3.13)

**`sherpa-onnx==2.0.3`** is a thin wrapper that requires `sherpa-onnx-core==2.0.3`, which holds the native libraries. Both are Apache-2.0, and both publish the platforms below (from the PyPI JSON):

| Platform | `sherpa-onnx` 2.0.3 wheel (SHA-256) | `sherpa-onnx-core` 2.0.3 wheel (SHA-256) |
|---|---|---|
| macOS ARM64 | `sherpa_onnx-2.0.3-cp313-cp313-macosx_11_0_arm64.whl` (`5d8794b2…9b40`) | `sherpa_onnx_core-2.0.3-py3-none-macosx_11_0_arm64.whl` (`ca19ab0a…5316`) |
| Windows x86-64 | `sherpa_onnx-2.0.3-cp313-cp313-win_amd64.whl` (`472329ad…6fab`) | `sherpa_onnx_core-2.0.3-py3-none-win_amd64.whl` (`798ba380…c59`) |
| Windows ARM64 (native) | `sherpa_onnx-2.0.3-cp313-cp313-win_arm64.whl` (`f6b9e3ae…6532`) | `sherpa_onnx_core-2.0.3-py3-none-win_arm64.whl` (`03efdd29…272f`) |

Also published for CPython 3.13: macOS universal2 and x86_64, Linux x86_64 and aarch64, and win32.

**C libraries for the future Windows app** (sherpa-onnx v2.0.3 release, digests as published), for example:
- `sherpa-onnx-v2.0.3-win-x64-shared-MD-Release-no-tts-lib.tar.bz2`, `sha256:ebf6e870…f045`
- `…-win-x64-shared-MT-Release-no-tts-lib.tar.bz2`, `sha256:06bfa330…6db16`
- `…-win-arm64-shared-MD-Release-no-tts-lib.tar.bz2`, `sha256:39cbd7c7…6941`

The Mac `vendor/` library is `sherpa-onnx-v2.0.3-osx-arm64-shared-no-tts-lib.tar.bz2`, published `sha256:fb8854a1…8818`.

## Evidence: the C ↔ Python comparison

**What it compares:**
- **Tools:** `spikes/sherpa-capi/compat.c` (C API) and `bench/tools/compat_py.py` (Python wheel), both reading the same `bench/configs/<candidate>.json` and the same three 16 kHz mono 16-bit reference clips.
- **The clips:** generated with macOS `say` by `bench/tools/make_reference_clips.sh`, so no personal voices; pinned by SHA-256.
- **Configs:** each pins every model file (SHA-256), the features (16000 Hz, 80-dim), the decoding (greedy search, 4 active paths, `modeling_unit`, hotword score, blank penalty), the endpointing rules (or the VAD/keyword-spotting settings), threads (1), the CPU provider, and streaming in 100 ms chunks with 800 ms tail padding.

**Per candidate, `compare.py` checks:**
1. **Effective configuration:** the engine's own config `ToString()` from both sides is **byte-identical**. C prints it from `c-api.cc`; Python prints `str(config)`.
   - **Settings the C API can't set** (`lm_scale` 0.5, `lodr_scale` 0.01, `temperature_scale` 2.0, `low_freq` 20, `high_freq` −400, `dither` 0, TensorRT cache paths `.`) are passed to Python as the C API's fixed values.
   - **Settings Python's `from_nemo_ctc()` and the keyword-spotter wrapper don't accept** (`modeling_unit`, `hotwords_score`) are set on the engine's config object.
   - The diff exposed each of these differences, and each was resolved by matching, never by ignoring.
2. **Library:** both sides report `2.0.3` / `38016c6e`.
3. **PCM:** the FNV-1a-64 of the float32 samples actually fed to the engine is identical on every clip (`72a0f4b0…`, `30aa55eb…`, `0e2b3b26…`).
4. **Results:** every transcript, token, timestamp, keyword detection and VAD segment is identical.

**Results** (`spikes/sherpa-capi/results/`):

| Run | Outcome |
|---|---|
| `compare-wheel-binaries`: the C program using the sherpa-onnx C API and ONNX Runtime bundled in the `sherpa-onnx-core` wheel | **ALL IDENTICAL: 5/5 candidates, 3/3 clips each** |
| `compare-release-lib`: the C program using the official 2.0.3 release C library in `vendor/` | 4/5 identical. Zipformer: **same text and tokens on all clips**; one timestamp on clip 3 is 3.16 s in C vs 3.12 s in Python (one 40 ms frame) |

**The Zipformer timestamp difference is the ONNX Runtime build, not sherpa-onnx:**
- **Deterministic on each side:** 5 of 5 repeated runs were byte-identical, both in C and in Python.
- **Different binaries, same release:** the wheel and the release C library bundle different ONNX Runtime 1.28.2 binaries (29,006,384 vs 28,775,120 bytes).
- **The proof:** running the C program with the **wheel's** ONNX Runtime (`DYLD_LIBRARY_PATH`) reproduces Python's 3.12 s exactly. So INT8 kernels from the two builds can move a boundary decision by one frame.
- **What it means:** for W5/W6 numbers to carry over *exactly* to the app, the app should ship the **same engine binaries** that were benchmarked: either the C API and ONNX Runtime from the `sherpa-onnx-core` wheel for that platform, or a release library re-verified with this comparison on that platform (W6 for Windows).

**What these clips say about accuracy:** nothing meaningful, and none of it is scored here. The Zipformer drops the first words of these short synthetic clips ("S OPEN SPOT IF I"); NeMo and Nemotron transcribe them almost perfectly. W5 measures accuracy on real speech.

## Licences and redistribution

| Component | Licence | Source of the finding | Redistribution in a free app |
|---|---|---|---|
| sherpa-onnx, sherpa-onnx-core | Apache-2.0 | GitHub `k2-fsa/sherpa-onnx` licence API; PyPI metadata | Allowed; keep the licence and NOTICE |
| ONNX Runtime 1.28.2 | MIT (Microsoft) | known licence of the project; not re-fetched in W4 | Allowed; keep the licence |
| Zipformer EN 20M | Apache-2.0 | archive README front-matter and HF `csukuangfj/…-20M-2023-02-17` card | Allowed. Trained on LibriSpeech (CC BY 4.0), so attribution is recommended |
| NeMo FastConformer streaming CTC 80 ms | **NGC Terms of Use**, "unless another License/Terms Of Use/EULA is clearly specified" | NGC API description of `stt_en_fastconformer_hybrid_large_streaming_80ms` | **Unresolved.** The NGC terms pages could not be read (JavaScript-only or 404), so redistribution rights aren't confirmed. The related HF model `nvidia/stt_en_fastconformer_hybrid_large_streaming_multi` is **CC-BY-4.0**; an export from that model would be a new candidate (not done in W4) |
| Nemotron speech streaming EN 0.6B | **NVIDIA Open Model License** | HF `nvidia/nemotron-speech-streaming-en-0.6b` card (`license: other`, link to the licence) | Permitted per the licence summary: commercial use allowed; "You may reproduce and distribute copies of the Model or Derivative Models"; must include the notice "Licensed by NVIDIA Corporation under the NVIDIA Open Model License" and a copy of the agreement. Rights end if safety guardrails are bypassed, or on litigation. **The licence body was read only through a summary;** confirm verbatim (including whether the ONNX/INT8 conversion is a "Derivative Model") before shipping |
| KWS Zipformer GigaSpeech 3.3M | Apache-2.0 (weights) | GitHub `pkufool/keyword-spotting-models` licence API; archive README "Apache License 2.0" | Weights allowed. **Caveat:** GigaSpeech's access terms say "non-commercial research and educational purposes". Its HF card also says "the license of the model is **independent** to that of the dataset" and "models trained on the GigaSpeech dataset may be eligible for commercial license… it is your responsibility to verify". Confirm with the maintainers (gigaspeech@speechcolab.org) before shipping |
| Silero VAD | MIT | GitHub `snakers4/silero-vad` licence API | Allowed; keep the licence |
| cJSON 1.7.18 (test harness only, not shipped) | MIT | the fetched `LICENSE` file | n/a |

## CPU requirements (what is and isn't verified)

- **Verified (Apple silicon):** every candidate ran on Apple M4 (ARM64 NEON) with 1 thread on the CPU provider.
- **Windows x86-64:**
  - **Not verified here.** ONNX Runtime's CPU kernels (MLAS) choose SSE/AVX2/AVX-512 code paths at run time. Whether the published 1.28.2 x64 binaries still run on processors **without AVX** (older Celeron/Pentium Silver) isn't documented in anything checked for W4.
  - **Action for W6:** run `compare.py` on the borrowed laptop and record its CPU flags. If possible, also try a pre-AVX machine.
- **Windows on ARM:** native `win_arm64` wheels and C libraries exist for 2.0.3 (see above), so **no x64 emulation is needed**. Whether the x64 build behaves identically under emulation (Prism) isn't verified, and isn't needed if the native ARM64 build is used.
- **Older Macs:**
  - **Intel:** `macosx_10_15_x86_64` wheels exist.
  - **Earlier macOS versions:** Jarvis 1.1 itself requires macOS 26 and Apple silicon. Running on older Macs is a later option.

## How to reproduce

```bash
python3.13 -m venv bench/.venv && bench/.venv/bin/pip install -r bench/requirements.txt
bench/tools/fetch_models.sh               # ~710 MB download into bench/models/, SHA-256 checked
bench/tools/make_reference_clips.sh       # 3 synthetic clips into bench/audio/reference/
make -C spikes/sherpa-capi compare              # C (vendor/ release lib) vs Python
make -C spikes/sherpa-capi compare-wheel-libs   # C (wheel's engine binaries) vs Python
```

The reference clips come from macOS `say`, so another machine may produce different audio. If a clip or model file doesn't match its SHA-256 in `bench/configs/*.json`, the Python harness refuses to run and `compare.py` stops. Regenerate the clips and re-pin them for that machine; the comparison is always within one machine. The C program doesn't hash files; it relies on that check and reports the PCM identity of what it decoded.
