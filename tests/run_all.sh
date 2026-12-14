#!/usr/bin/env bash
# Runs every headless check. Exit code 1 on any failure.
#   GODOT=/path/to/godot tests/run_all.sh
set -u
GODOT="${GODOT:-godot}"
cd "$(dirname "$0")/.."
LOG="$(mktemp -d)"
fail=0

check() {  # check <name> <log> <required pattern>
	if grep -qE "SCRIPT ERROR|Parse Error|ERROR:" "$2"; then
		echo "FAIL $1: errors in output"; grep -E "SCRIPT ERROR|Parse Error|ERROR:" "$2" | head -5; fail=1
	elif ! grep -qE "$3" "$2"; then
		echo "FAIL $1: expected /$3/"; tail -5 "$2"; fail=1
	else
		echo "ok   $1"
	fi
}

"$GODOT" --headless --path . --import > "$LOG/import.log" 2>&1

"$GODOT" --headless --path . --script res://tests/test_content.gd > "$LOG/content.log" 2>&1
check content "$LOG/content.log" "^OK$"

timeout 60 "$GODOT" --headless --path . -- --host --bot-drive --quit-after=15 > "$LOG/drive.log" 2>&1
check bot-drive "$LOG/drive.log" "\[report\].*grounded=true.*\(driver\)"

timeout 60 "$GODOT" --headless --path . -- --host --bot-exit --quit-after=8 > "$LOG/exit.log" 2>&1
check bot-exit "$LOG/exit.log" "\[report\].*\(outside, warmth"

# Two peers: host stays, client steps outside; the host must see it outside.
timeout 60 "$GODOT" --headless --path . -- --host --quit-after=10 > "$LOG/host.log" 2>&1 &
host_pid=$!
sleep 2
timeout 60 "$GODOT" --headless --path . -- --join=127.0.0.1 --bot-exit --quit-after=14 > "$LOG/client.log" 2>&1
wait "$host_pid"
check two-peers "$LOG/host.log" "\[report\].*players=\[.*,.*\(outside, warmth"

# Two peers again: the client quits first and reports how smoothly it saw the crawler.
timeout 60 "$GODOT" --headless --path . -- --host --bot-drive --quit-after=14 > "$LOG/host2.log" 2>&1 &
host_pid=$!
sleep 2
timeout 60 "$GODOT" --headless --path . -- --join=127.0.0.1 --quit-after=8 > "$LOG/client2.log" 2>&1
wait "$host_pid"
check client-smoothing "$LOG/client2.log" "\[smooth\].*received=[1-9]"

exit "$fail"
