import json
import sys
import urllib.request
from pathlib import Path

DEST = Path(__file__).resolve().parent / "third_party" / "polyhaven_models"
API = "https://api.polyhaven.com/files/{}"
MODELS = [
    "wine_barrel_01",
    "wooden_crate_02",
    "wooden_bucket_01",
    "wooden_lantern_01",
    "wooden_ladder",
    "wooden_stool_02",
    "ceramic_pot",
    "wooden_bucket_02",
    "wooden_crate_01",
    "picke_dirty_01",
    "rusted_spade_01",
    "WoodenTable_01",
]


def _get(url):
    request = urllib.request.Request(url, headers={"User-Agent": "u237-asset-pipeline"})
    return urllib.request.urlopen(request).read()


def fetch(asset, res="1k"):
    folder = DEST / asset
    entry = json.loads(_get(API.format(asset)))["gltf"][res]["gltf"]
    main = folder / f"{asset}.gltf"
    if main.exists():
        return main
    for rel, info in entry["include"].items():
        target = folder / rel
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(_get(info["url"]))
    main.write_bytes(_get(entry["url"]))
    print(main)
    return main


if __name__ == "__main__":
    for name in MODELS:
        fetch(name)
    sys.exit(0)
