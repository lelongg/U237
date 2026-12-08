#!/usr/bin/env bash
set -uo pipefail

usage() { echo "usage: $0 <scenario.json> [--video] [--renderer forward_plus|mobile|gl_compatibility] [--touch-ui] [--fps N] [--resolution WxH] [--quality low|high] [--join ws://host:port] [--host PORT] [--online-menu ws://host:port] [--room CODE]" >&2; exit 2; }
[ $# -ge 1 ] || usage

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCENARIO="$(realpath "$1")"; shift
VIDEO=0
EXTRA=()
RENDERER="${GODOT_RENDERER:-forward_plus}"
FPS=60
RESOLUTION=960x540
SPARSE="${SPARSE_RENDER:-1}"
NET=0
while [ $# -gt 0 ]; do
  case "$1" in
    --video) VIDEO=1 ;;
    --touch-ui) EXTRA+=(--touch-ui) ;;
    --join) EXTRA+=(--join="$2"); NET=1; shift ;;
    --host) EXTRA+=(--net=host --port="$2"); NET=1; shift ;;
    --online-menu) EXTRA+=(--online-ui=1 --server-url="$2"); NET=1; shift ;;
    --room) EXTRA+=(--room="$2"); shift ;;
    --renderer) RENDERER="$2"; shift ;;
    --fps) FPS="$2"; shift ;;
    --resolution) RESOLUTION="$2"; shift ;;
    --quality) EXTRA+=(--quality="$2"); shift ;;
    *) usage ;;
  esac
  shift
done

NAME="$(basename "$SCENARIO" .json)"
SCENE=()
SCENE_PATH="$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1])).get("scene", ""))' "$SCENARIO")"
[ -n "$SCENE_PATH" ] && SCENE=("$SCENE_PATH")
LOBBY="$(python3 -c 'import json, sys; print(int(json.load(open(sys.argv[1])).get("lobby", False)))' "$SCENARIO")"
[ "$LOBBY" = 0 ] && EXTRA+=(--autostart=1)
REALTIME="$(python3 -c 'import json, sys; print(int(json.load(open(sys.argv[1])).get("realtime", False)))' "$SCENARIO")"
OUT="$ROOT/out/$NAME"
rm -rf "$OUT"; mkdir -p "$OUT"

case "$RENDERER" in
  gl_compatibility) DRIVER=(--rendering-driver opengl3) ;;
  *) DRIVER=(--rendering-driver vulkan) ;;
esac

if [ ! -d "$ROOT/game/.godot/imported" ] || [ -n "$(find "$ROOT/game/assets" -newer "$ROOT/game/.godot" -print -quit 2>/dev/null)" ]; then
  godot --headless --path "$ROOT/game" --import >"$OUT/import.log" 2>&1
  touch "$ROOT/game/.godot"
fi

MOVIE=()
if [ "$SPARSE" = 1 ] && [ "$VIDEO" = 0 ]; then
  EXTRA+=(--sparse-render="${SPARSE_RENDER_LEAD:-10}")
  [ "$NET" = 1 ] && EXTRA+=(--pace-fps="$FPS")
fi
if [ "$VIDEO" = 1 ]; then
  mkdir -p "$OUT/frames"
  MOVIE=(--write-movie "$OUT/frames/f.png")
fi

START=$(date +%s.%N)
if [ "$REALTIME" = 1 ]; then
  RENDERER=headless
  godot --headless --path "$ROOT/game" --audio-driver Dummy --max-fps "$FPS" "${SCENE[@]}" \
    -- --scenario="$SCENARIO" --out="$OUT" "${EXTRA[@]}" >"$OUT/godot.log" 2>&1
else
  xvfb-run -a -s "-screen 0 $(python3 -c 'import sys; w, h = map(int, sys.argv[1].split("x")); print(f"{max(w, 1280)}x{max(h, 720)}x24")' "$RESOLUTION")" \
    godot --path "$ROOT/game" --audio-driver Dummy --rendering-method "$RENDERER" "${DRIVER[@]}" \
    --fixed-fps "$FPS" --resolution "$RESOLUTION" "${MOVIE[@]}" "${SCENE[@]}" \
    -- --scenario="$SCENARIO" --out="$OUT" "${EXTRA[@]}" >"$OUT/godot.log" 2>&1 &
  GODOT=$!
  while kill -0 "$GODOT" 2>/dev/null && ! grep -q "^harness: done" "$OUT/godot.log"; do sleep 1; done
  for _ in $(seq "${EXIT_GRACE_S:-10}"); do kill -0 "$GODOT" 2>/dev/null || break; sleep 1; done
  if kill -0 "$GODOT" 2>/dev/null; then
    echo "== $NAME: le moteur ne quitte pas après la fin du scénario, arrêté (résultat lu dans report.json)"
    pkill -KILL -P "$GODOT" 2>/dev/null; kill -KILL "$GODOT" 2>/dev/null
    wait "$GODOT" 2>/dev/null
    python3 -c 'import json, sys; sys.exit(0 if json.load(open(sys.argv[1]))["passed"] else 1)' "$OUT/report.json"
  else
    wait "$GODOT"
  fi
fi
CODE=$?
END=$(date +%s.%N)

if [ "$VIDEO" = 1 ] && ls "$OUT"/frames/*.png >/dev/null 2>&1; then
  AUDIO=()
  if [ -s "$OUT/frames/f.wav" ]; then
    mv "$OUT/frames/f.wav" "$OUT/audio.wav"
    AUDIO=(-i "$OUT/audio.wav" -c:a aac -b:a 128k -shortest)
  fi
  ffmpeg -loglevel error -y -framerate "$FPS" -pattern_type glob -i "$OUT/frames/*.png" "${AUDIO[@]}" -c:v libx264 -pix_fmt yuv420p "$OUT/run.mp4"
  ffmpeg -loglevel error -y -pattern_type glob -i "$OUT/frames/*.png" \
    -vf "select='not(mod(n\,15))',scale=320:-1,tile=4x3" -frames:v 1 "$OUT/contact_sheet.png"
  rm -rf "$OUT/frames"
fi

IGNORED='^$'
[ "$VIDEO" = 1 ] && IGNORED='^ERROR: [0-9]+ resources still in use at exit'
ERRORS=$(grep -E "SCRIPT ERROR|^ERROR|Parse Error" "$OUT/godot.log" | grep -cvE "$IGNORED" || true)
printf '{"exit_code": %d, "wall_time_s": %.1f, "engine_errors": %d, "renderer": "%s"}\n' \
  "$CODE" "$(echo "$END - $START" | bc)" "$ERRORS" "$RENDERER" > "$OUT/run_meta.json"

echo "== $NAME: exit=$CODE engine_errors=$ERRORS out=$OUT"
grep -E "SCRIPT ERROR|^ERROR|ASSERT FAILED" "$OUT/godot.log" | head -20
ls "$OUT"
[ "$CODE" = 0 ] && [ "$ERRORS" = 0 ]
