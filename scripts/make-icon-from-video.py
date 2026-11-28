#!/usr/bin/env python3
"""Build the app icon + website icons from the Jarvis Logo (Violet) video.

  python3 scripts/make-icon-from-video.py "<Jarvis Logo Violet.mp4>"

Takes one frame (the tile itself is static; only the core animates), cuts the tile
out of the black background, and writes Resources/AppIcon.{png,icns} plus
website/img + docs/img icons. Needs ffmpeg, Pillow, numpy and iconutil.
"""
import subprocess, sys, tempfile, shutil, pathlib
import numpy as np
from PIL import Image, ImageFilter
from scipy import ndimage

root = pathlib.Path(__file__).resolve().parent.parent
video = sys.argv[1]
tmp = pathlib.Path(tempfile.mkdtemp())
subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", video, "-vf", "fps=4", str(tmp / "%02d.png")], check=True)
frames = sorted(tmp.glob("*.png"))
core = lambda p: np.array(Image.open(p).convert("L").crop((250, 300, 520, 420))).mean()
best = max(frames, key=core)  # frame where the glowing core is brightest
rgb = Image.open(best).convert("RGB")
a = np.array(rgb).astype(int)

# Background = near-black region connected to the corners; the tile is everything else.
bg = a.sum(2) < 60
lab, _ = ndimage.label(bg)
outside = lab == lab[0, 0]
mask = ~outside
mask = ndimage.binary_fill_holes(mask)
ys, xs = np.where(mask)
box = (xs.min(), ys.min(), xs.max() + 1, ys.max() + 1)
alpha = Image.fromarray((mask * 255).astype("uint8")).filter(ImageFilter.GaussianBlur(0.8))
tile = rgb.copy(); tile.putalpha(alpha)
tile = tile.crop(box)

N = 1024; S = 880  # same visual margin as the previous icon
tile = tile.resize((S, S), Image.LANCZOS)
icon = Image.new("RGBA", (N, N), (0, 0, 0, 0))
icon.paste(tile, ((N - S) // 2, (N - S) // 2), tile)
icon.save(root / "Resources/AppIcon.png")

iconset = tmp / "AppIcon.iconset"; iconset.mkdir()
for base in (16, 32, 128, 256, 512):
    icon.resize((base, base), Image.LANCZOS).save(iconset / f"icon_{base}x{base}.png")
    icon.resize((base * 2, base * 2), Image.LANCZOS).save(iconset / f"icon_{base}x{base}@2x.png")
subprocess.run(["iconutil", "-c", "icns", str(iconset), "-o", str(root / "Resources/AppIcon.icns")], check=True)

# Website icons: the tile alone, no margin.
for d in ("website/img", "docs/img"):
    for name, px in (("apple-touch-icon.png", 180), ("favicon-32.png", 32), ("icon-64.png", 64)):
        tile.resize((px, px), Image.LANCZOS).save(root / d / name)
shutil.rmtree(tmp)
print("done, frame:", best.name)
