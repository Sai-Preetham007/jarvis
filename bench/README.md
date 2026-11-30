# Speech benchmark kit (Phase 0, W4–W6)

Voice recordings, generated clips and downloaded models stay local (`audio/`, `models/`, `.venv/` are git-ignored). Only configs, hashes, scripts and results are committed.

**Pinned interpreter:** CPython 3.13, the same minor version on Mac and Windows.

```bash
python3.13 -m venv bench/.venv            # Windows: py -3.13 -m venv bench\.venv
bench/.venv/bin/pip install -r bench/requirements.txt
```

## W4 (done): model compatibility

- **[`models.md`](models.md):** the sherpa-onnx version decision (**2.0.3**), the compatibility table, model archives, SHA-256 values, sizes, licences, CPU notes, and the C ↔ Python evidence.
- **`configs/<candidate>.json`:** the shared configurations both harnesses read (model files and hashes, features, decoding, endpointing / keyword spotting / VAD, threads, provider, streaming, input clips). `configs/keywords-hey-jarvis.txt` is the keyword file.
- **`tools/fetch_models.sh`:** downloads the candidates into `models/`, checks their pinned SHA-256 and extracts them.
- **`tools/make_reference_clips.sh`:** 3 synthetic reference clips (macOS `say`) into `audio/reference/`.
- **`tools/compat_py.py`:** the Python-wheel half of the compatibility test; the C half is `spikes/sherpa-capi/`.

## Tools

- **`tools/procmon.py`:** the process-tree resource sampler, used for the W0 baseline and by W5:
  - **RSS_tree:** every 100 ms; its peak is the W5 pass/fail RAM metric.
  - **USS_tree:** every 1 s, on its own thread.
  - **CPU:** over whole 1 s windows.

  Nothing is subtracted, and it works the same on macOS and Windows.

## W5: speech benchmark (Mac)

**[`METHOD.md`](METHOD.md)** is the frozen method. It was committed before the first run, and holds the runtime freeze, datasets, procedures, metrics, the statistical acceptance rule and the thresholds.

| Path | What it is |
|---|---|
| `runtime/*.lock.json` | the frozen sherpa-onnx 2.0.3 native binaries (macOS ARM64, Windows x86-64); `tools/freeze_runtime.py freeze\|verify` |
| `datasets/fetch.py` | downloads LibriSpeech dev-clean, DEMAND, EdAcc (Indian-English rows) and Svarah (with the owner's HF token), all pinned in `datasets/sources.lock.json` |
| `datasets/build.py` | the synthetic sets (macOS voices), dictation sessions, noise mixes, the latency set and the idle mix; writes `manifest.csv` (committed) and the local audio and reference texts |
| `datasets/commands-spoken-v1.json`, `datasets/wake-positives-v1.json` | the frozen spoken prompt lists |
| `run.py` | the controller: `run.py --models compatible --set manifest.csv --repeats 3` |
| `worker.py` | one fresh process per job; verifies the loaded engine binaries against the lock |
| `score.py` | metrics, confidence bounds and verdicts → `results/results-<machine>-<date>.json` |
| `jarvisbench/` | shared code: engines, decode procedures, process-tree monitor, statistics, text normalisation |
| `recording/` | the kit for consented real-speaker recordings (the rows still marked "NOT MEASURED ON REAL SPEECH") |

Raw per-item outputs stay local in `results/raw/`.

### Results (Mac, 2026-11-30): [`results/REPORT-mac-2026-11-30.md`](results/REPORT-mac-2026-11-30.md)

| | Zipformer EN 20M | Nemotron 0.6B (provisional licence) |
|---|---|---|
| Indian-English dictation WER, clean (120 speakers; Apple en_IN 23.3%) | 40.7% (1.75 × Apple, **FAIL**) | **17.7%** (pooled 0.76 × Apple, **PASS**). Svarah only (115 speakers, 19 accents): **1.26 × Apple**, worse than Apple but within the 1.5 × bar; EdAcc conversation (5 speakers): 0.48 × |
| Peak RSS_tree, active (≤ 600 MB) | 166–169 MB **PASS** | 1,354–1,576 MB **FAIL** (footprint 1.86 GB) |
| Hold-to-talk latency, warm median (≤ 600 ms) | 15–16 ms **PASS** | 237–364 ms **PASS** |
| False actions on negative audio (≤ 1%) | 0% **PASS** | 0.66% **PASS** |
| Destructive false positives (0) | 0 (PROVISIONAL) | 20 **FAIL** (16 from written-only negatives) |

**Wake pipeline (VAD + "Hey Jarvis" spotting):**
- idle CPU 0.59% of one core **PASS**
- 0 false wakes in 9.3 h of test-split negatives (upper bound 0.32/h) **PASS**
- misses 9% on synthetic voices (real speech pending)

**Commands, misresolution and wake misses** are measured on synthetic voices only (**NOT MEASURED ON REAL SPEECH**), until the `recording/` kit is used.

## W6 (not started)

The same `run.py` on the borrowed Windows laptop, using `runtime/sherpa-onnx-2.0.3-windows-x64.lock.json`.
