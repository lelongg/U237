#!/usr/bin/env bash
set -uo pipefail

usage() { echo "usage: $0 <client_scenario.json>... [--server-scenario server.json | --host-scenario host.json] [--renderer forward_plus|gl_compatibility] [--video] [--fps N] [--touch-ui] [--latency ONE_WAY_MS[:JITTER_MS]]" >&2; exit 2; }
[ $# -ge 1 ] || usage

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PORT="${NET_PORT:-8910}"
SCENARIOS=()
OPTS=()
LATENCY=""
SERVER_SCENARIO=()
SERVER_ALLOWED=""
HOST_SCENARIO=""
while [ $# -gt 0 ]; do
  case "$1" in
    --video) OPTS+=(--video) ;;
    --renderer) OPTS+=(--renderer "$2"); shift ;;
    --latency) LATENCY="$2"; shift ;;
    --server-scenario)
      SERVER_NAME="$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1])).get("name", ""))' "$2")"
      mkdir -p "$ROOT/out/$SERVER_NAME"
      SERVER_SCENARIO=(--scenario="$(realpath "$2")" --out="$ROOT/out/$SERVER_NAME")
      SERVER_ALLOWED="$(python3 -c 'import json, sys; print("\n".join(json.load(open(sys.argv[1])).get("allowed_server_errors", [])))' "$2")"
      shift ;;
    --host-scenario) HOST_SCENARIO="$2"; shift ;;
    --fps) OPTS+=(--fps "$2"); shift ;;
    --touch-ui) OPTS+=(--touch-ui) ;;
    *.json) SCENARIOS+=("$1") ;;
    *) usage ;;
  esac
  shift
done

AUTOSTART="$(python3 -c '
import json, sys
specs = [json.load(open(p)) for p in sys.argv[1:]]
print(0 if any(s.get("lobby") for s in specs) else sum(1 for s in specs if not s.get("join_delay_s")))
' "${SCENARIOS[@]}")"

SERVER_ROOM=()
ROOM_CODE="$(python3 -c '
import json, sys
print(next((json.load(open(p)).get("server_room", "") for p in sys.argv[1:] if json.load(open(p)).get("server_room")), ""))
' "${SCENARIOS[@]}")"
[ -n "$ROOM_CODE" ] && SERVER_ROOM=(--room-code="$ROOM_CODE")

mkdir -p "$ROOT/out"
godot --headless --path "$ROOT/game" --import >/dev/null 2>&1
touch "$ROOT/game/.godot"
SERVER_LOG="$ROOT/out/net_server.log"
if [ -n "$HOST_SCENARIO" ]; then
  HOST_NAME="$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1])).get("name", ""))' "$HOST_SCENARIO")"
  rm -f "$ROOT/out/$HOST_NAME/godot.log"
  "$ROOT/tools/run_scenario.sh" "$HOST_SCENARIO" "${OPTS[@]}" --host "$PORT" >"$SERVER_LOG" 2>&1 &
  SERVER=$!
  for _ in $(seq 300); do
    grep -qs "listening on port" "$ROOT/out/$HOST_NAME/godot.log" && break
    sleep 0.2
  done
  cp "$ROOT/out/$HOST_NAME/godot.log" "$SERVER_LOG" 2>/dev/null
else
  godot --headless --path "$ROOT/game" --audio-driver Dummy -- --net=server --port="$PORT" --seed=237 --autostart="$AUTOSTART" "${SERVER_ROOM[@]}" "${SERVER_SCENARIO[@]}" >"$SERVER_LOG" 2>&1 &
  SERVER=$!
fi
trap 'kill $SERVER 2>/dev/null' EXIT
for _ in $(seq 50); do
  grep -q "listening on port" "$SERVER_LOG" && break
  sleep 0.2
done
if ! grep -q "listening on port" "$SERVER_LOG"; then
  echo "== server did not start, see $SERVER_LOG" >&2
  cat "$SERVER_LOG" >&2
  exit 1
fi

CLIENT_PORT="$PORT"
if [ -n "$LATENCY" ]; then
  CLIENT_PORT=$((PORT + 1))
  JITTER=0
  [[ "$LATENCY" == *:* ]] && JITTER="${LATENCY#*:}"
  python3 "$ROOT/tools/latency_proxy.py" "$CLIENT_PORT" "$PORT" "${LATENCY%%:*}" "$JITTER" >"$ROOT/out/net_proxy.log" 2>&1 &
  PROXY=$!
  trap 'kill $SERVER $PROXY 2>/dev/null' EXIT
  sleep 0.5
fi

PIDS=()
for s in "${SCENARIOS[@]}"; do
  HOW="$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1])).get("net_client", "join"))' "$s")"
  DELAY="$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1])).get("join_delay_s", 0))' "$s")"
  ROOM="$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1])).get("room", ""))' "$s")"
  ROOM_OPT=()
  [ -n "$ROOM" ] && ROOM_OPT=(--room "$ROOM")
  DATA_NAME="$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1])).get("user_data", ""))' "$s")"
  USER_DATA="${TMPDIR:-/tmp}/u237-userdata/${DATA_NAME:-$(basename "$s" .json)}"
  rm -rf "$USER_DATA"; mkdir -p "$USER_DATA"
  if [ "$HOW" = menu ]; then
    (sleep "$DELAY"; XDG_DATA_HOME="$USER_DATA" "$ROOT/tools/run_scenario.sh" "$s" "${OPTS[@]}" "${ROOM_OPT[@]}" --online-menu "ws://127.0.0.1:$CLIENT_PORT") &
  else
    (sleep "$DELAY"; XDG_DATA_HOME="$USER_DATA" "$ROOT/tools/run_scenario.sh" "$s" "${OPTS[@]}" --join "ws://127.0.0.1:$CLIENT_PORT") &
  fi
  PIDS+=($!)
done
STATUS=0
for p in "${PIDS[@]}"; do
  wait "$p" || STATUS=1
done

if [ -n "$HOST_SCENARIO" ]; then
  wait "$SERVER" || STATUS=1
  SERVER_LOG="$ROOT/out/$HOST_NAME/godot.log"
else
  if [ ${#SERVER_SCENARIO[@]} -gt 0 ]; then
    for _ in $(seq "${SERVER_GRACE_S:-20}"); do
      kill -0 "$SERVER" 2>/dev/null || break
      sleep 1
    done
  fi
  kill "$SERVER" 2>/dev/null
  wait "$SERVER" 2>/dev/null
  if grep -q "harness: ASSERT FAILED" "$SERVER_LOG"; then
    echo "== server: scénario serveur en échec"
    grep "harness: ASSERT FAILED" "$SERVER_LOG" | head -10
    STATUS=1
  fi
fi
ERROR_LINES="$(grep -E "SCRIPT ERROR|^ERROR|Parse Error" "$SERVER_LOG" || true)"
SERVER_ALLOWED="ready_state != STATE_OPEN${SERVER_ALLOWED:+$'\n'$SERVER_ALLOWED}"
if [ -n "$SERVER_ALLOWED" ]; then
  ERROR_LINES="$(printf '%s\n' "$ERROR_LINES" | grep -vF -- "$SERVER_ALLOWED" || true)"
fi
SERVER_ERRORS=$(printf '%s' "$ERROR_LINES" | grep -c . || true)
echo "== server: engine_errors=$SERVER_ERRORS log=$SERVER_LOG"
printf '%s\n' "$ERROR_LINES" | head -10
[ "$STATUS" = 0 ] && [ "$SERVER_ERRORS" = 0 ]
