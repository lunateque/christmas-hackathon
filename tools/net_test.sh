#!/usr/bin/env bash
# Online test on one machine: a lobby service, the room it starts, two headless players and a third who comes
# into the running party.
#   tools/net_test.sh /path/to/godot
# Exit code 0 when all three players pass. Logs go to $OUT (default: a temp folder).
set -u
GODOT="${1:?path to the Godot binary}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${OUT:-$(mktemp -d)}"
export KONF_LOBBY_PORT=9050 KONF_LOBBY_URL=ws://127.0.0.1:9050
export KONF_ROOM_PORT_MIN=9150 KONF_ROOM_URL='ws://127.0.0.1:{port}' KONF_MAX_ROOMS=2
CODE="$OUT/code.txt"; rm -f "$CODE" "$CODE.started"
"$GODOT" --headless --path "$ROOT" -- --lobby --local-only > "$OUT/lobby.log" 2>&1 &
LOBBY=$!
sleep 3
"$GODOT" --headless --path "$ROOT" -s res://game/tests/net_test.gd -- role=a "file=$CODE" > "$OUT/a.log" 2>&1 &
A=$!
"$GODOT" --headless --path "$ROOT" -s res://game/tests/net_test.gd -- role=c "file=$CODE" > "$OUT/c.log" 2>&1 &
C=$!
"$GODOT" --headless --path "$ROOT" -s res://game/tests/net_test.gd -- role=b "file=$CODE" > "$OUT/b.log" 2>&1
B_RC=$?
wait $A; A_RC=$?
wait $C; C_RC=$?
kill $LOBBY 2>/dev/null
grep -h "^\[a\]\|^\[b\]\|^\[c\]" "$OUT/a.log" "$OUT/b.log" "$OUT/c.log"
echo "logs: $OUT"
[ $A_RC -eq 0 ] && [ $B_RC -eq 0 ] && [ $C_RC -eq 0 ]
