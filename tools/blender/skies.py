import sys
import urllib.request
from pathlib import Path

import bpy
import numpy as np
from PIL import Image

SKIES = {
    "sky_day": ("overcast_soil_puresky", 1.8),
    "sky_dusk": ("kloppenheim_01_puresky", 1.6),
    "sky_night": ("kloppenheim_07_puresky", 1.8),
}
KEY = 0.45
URL = "https://dl.polyhaven.org/file/ph-assets/HDRIs/hdr/2k/{}_2k.hdr"
CACHE = Path(__file__).resolve().parents[2] / "out" / "skies"

out_dir = Path(sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "game/assets") / "sky"


def _get(url):
    request = urllib.request.Request(url, headers={"User-Agent": "u237-asset-pipeline"})
    return urllib.request.urlopen(request).read()


def tonemap(path, exposure):
    img = bpy.data.images.load(str(path))
    w, h = img.size
    px = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)[::-1, :, :3]
    upper = px[: h // 2]
    px = px * (KEY / np.median(upper.mean(axis=2)))
    ldr = 1.0 - np.exp(-np.power(px, exposure) )
    srgb = np.where(ldr <= 0.0031308, ldr * 12.92, 1.055 * np.power(np.clip(ldr, 0.0031308, None), 1 / 2.4) - 0.055)
    return Image.fromarray((np.clip(srgb, 0, 1) * 255 + 0.5).astype(np.uint8))


def main():
    CACHE.mkdir(parents=True, exist_ok=True)
    out_dir.mkdir(parents=True, exist_ok=True)
    for name, (asset, exposure) in SKIES.items():
        src = CACHE / f"{asset}.hdr"
        if not src.exists():
            src.write_bytes(_get(URL.format(asset)))
        tonemap(src, exposure).save(out_dir / f"{name}.jpg", quality=90)
        print(f"{name}.jpg <- {asset}")


if __name__ == "__main__":
    main()
