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

## W5 / W6 (not started)

The benchmark method, dataset and thresholds are defined in the Phase 0 plan. W5 runs only the candidates marked COMPATIBLE in `models.md`.
