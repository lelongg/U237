#!/usr/bin/env bash
set -euo pipefail

godot="${GODOT:-godot}"
out="${1:-build/web}"
root="$(cd "$(dirname "$0")/.." && pwd)"
mkdir -p "$out"
out="$(cd "$out" && pwd)"
log="$(mktemp)"

"$godot" --headless --path "$root/game" --export-release Web "$out/index.html" 2>&1 | tee "$log"
"$godot" --headless --path "$root/game" --export-pack "Web Desktop" "$out/index_desktop.pck" 2>&1 | tee -a "$log"
cp "$root/game/web/manifest.webmanifest" "$out/"
test -f "$out/index.wasm"
test -f "$out/index.pck"
test -f "$out/index_desktop.pck"
! grep -E "^ERROR" "$log"
