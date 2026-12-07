import json
import sys
import urllib.request
from pathlib import Path

DEST = Path(__file__).resolve().parent / "textures" / "polyhaven"
API = "https://api.polyhaven.com/files/{}"
MAPS = {"diff": "Diffuse", "nor": "nor_gl", "rough": "Rough"}
ASSETS = {
    "damaged_plaster": "1k",
    "grey_roof_tiles_02": "1k",
    "ceramic_roof_01": "1k",
    "cobblestone_floor_001": "1k",
    "brown_mud_02": "1k",
    "marble_cliff_05": "1k",
    "aerial_grass_rock": "1k",
}


def _get(url):
    request = urllib.request.Request(url, headers={"User-Agent": "u237-asset-pipeline"})
    return urllib.request.urlopen(request).read()


def fetch(asset, res):
    files = json.loads(_get(API.format(asset)))
    for short, key in MAPS.items():
        target = DEST / f"{asset}_{short}.jpg"
        if not target.exists():
            target.write_bytes(_get(files[key][res]["jpg"]["url"]))
            print(target.name)


if __name__ == "__main__":
    for name, resolution in ASSETS.items():
        fetch(name, resolution)
    sys.exit(0)
