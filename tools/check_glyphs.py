import pathlib
import sys

from fontTools.ttLib import TTFont

ROOT = pathlib.Path(__file__).resolve().parent.parent / "game"
SKIP = {"addons", ".godot", "assets", "scenarios"}

covered = set()
for font in (ROOT / "ui" / "fonts").glob("*.woff2"):
    covered |= set(TTFont(font).getBestCmap())

missing = {}
for path in ROOT.rglob("*"):
    if path.suffix not in {".gd", ".tscn", ".tres"} or SKIP & set(path.relative_to(ROOT).parts):
        continue
    for char in path.read_text(encoding="utf-8", errors="ignore"):
        if ord(char) > 127 and ord(char) not in covered:
            missing.setdefault(char, set()).add(str(path.relative_to(ROOT)))

for char, paths in sorted(missing.items()):
    print(f"glyph U+{ord(char):04X} {char!r} absent des polices de game/ui/fonts : {', '.join(sorted(paths))}")
sys.exit(1 if missing else 0)
