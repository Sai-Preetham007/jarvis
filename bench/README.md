# Speech benchmark kit (Phase 0, W4–W6)

This folder will hold the model compatibility table, the benchmark method and runner, and the results files. Voice recordings and downloaded models stay local and are git-ignored.

**Pinned interpreter:** CPython 3.13, the same minor version on Mac and Windows.

```bash
python3.13 -m venv bench/.venv            # Windows: py -3.13 -m venv bench\.venv
bench/.venv/bin/pip install -r bench/requirements.txt
```

## Tools available now

- **`tools/procmon.py`:** the process-tree resource sampler, used both for the W0 baseline of Jarvis 1.1 and by the W5 benchmark. It reports:
  - **RSS_tree:** summed over the process and all its children, sampled every 100 ms. Its peak is the W5 pass/fail RAM metric.
  - **USS_tree:** sampled every 1 s, on its own thread so it never slows the RSS sampling. For interpretation only.
  - **CPU:** over whole 1-second windows, as % of one core and normalised over all cores.

  Nothing is subtracted. It works the same on macOS and Windows (`psutil`).
