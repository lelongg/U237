#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

if ! command -v gdlint >/dev/null; then
  pip install --break-system-packages -q "gdtoolkit==4.*"
fi
if ! python3 -c "import fontTools, brotli" 2>/dev/null; then
  pip install --break-system-packages -q fonttools brotli
fi

mapfile -t files < <(git ls-files '*.gd' ':!:game/addons/*')
if [[ "${1:-}" == "--fix" ]]; then
  gdformat "${files[@]}"
else
  gdformat --check "${files[@]}"
fi
gdlint "${files[@]}"
python3 tools/check_glyphs.py

python3 -c "import shapely" 2>/dev/null || pip install --break-system-packages -q shapely
python3 tools/level/check_village.py >/dev/null || { python3 tools/level/check_village.py; echo "village: interpénétrations détectées" >&2; exit 1; }
