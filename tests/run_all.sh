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

"$GODOT" --headless --path . --script res://tests/test_systems.gd > "$LOG/systems.log" 2>&1
check systems "$LOG/systems.log" "^OK$"

"$GODOT" --headless --path . --script res://tests/test_threats.gd > "$LOG/threats.log" 2>&1
check threats "$LOG/threats.log" "^OK$"

timeout 60 "$GODOT" --headless --path . -- --test-range --host --quick-start --bot-drive --quit-after=15 > "$LOG/drive.log" 2>&1
check bot-drive "$LOG/drive.log" "\[report\].*grounded=true.*\(driver\)"
# The KV-4 model is loaded and its belts and wheels move with the crawler.
check crawler-model "$LOG/drive.log" "\[visuals\] peer=1 model=true belts=4 spinners=[1-9][0-9]* .*travel=[1-9]"
# The furnished interior: all 17 props placed (stove, bunks, bench, table, bays, seats, dash, lamps).
check interior-props "$LOG/drive.log" "\[visuals\] peer=1 .*props=17 "
# Windows: the model's glass is see-through; ribs, pipes, window linings and kit are dressed in.
check interior-windows "$LOG/drive.log" "\[visuals\] peer=1 .*glass=2 dressing=[3-9][0-9][0-9] "
# The bot drives a right-hand circle: the living module bends at the hitch.
check hitch-bends "$LOG/drive.log" "\[visuals\] peer=1 .*hitch_yaw=([1-9]|[1-3][0-9])\.[0-9]"

timeout 60 "$GODOT" --headless --path . -- --test-range --host --bot-exit --quit-after=8 > "$LOG/exit.log" 2>&1
check bot-exit "$LOG/exit.log" "\[report\].*\(outside, warmth"

# Match loop: drive to the evac beacon, win, start a new match.
timeout 90 "$GODOT" --headless --path . -- --test-range --host --quick-start --bot-evac --bot-restart --quit-after=40 > "$LOG/evac.log" 2>&1
check evac-victory "$LOG/evac.log" "^\[session\] phase=RESULT"
check new-match "$LOG/evac.log" "\[session\] peer=1 phase=PLAYING .*matches=2"
check horn "$LOG/evac.log" "horns=1"
check result-stats "$LOG/evac.log" "^\[result\] Пройдено: 1[3-6][0-9] м \| Пального в баку: [0-9]+ л \| Вилазок: 0 \| Замерзали: ніхто"

# Briefing keeps the engine locked.
timeout 60 "$GODOT" --headless --path . -- --test-range --host --bot-drive --quit-after=6 > "$LOG/briefing.log" 2>&1
check briefing-lock "$LOG/briefing.log" "\[report\].*crawler_pos=\(0\.0, [0-9.]+, 0\.0\)"

# Sorties: the host creeps along stop-and-go, the client goes out and back 10 times.
timeout 120 "$GODOT" --headless --path . -- --test-range --host --quick-start --bot-crawl --quit-after=60 > "$LOG/crawl.log" 2>&1 &
host_pid=$!
sleep 2
timeout 120 "$GODOT" --headless --path . -- --test-range --join=127.0.0.1 --bot-sortie=10 --quit-after=80 > "$LOG/sortie.log" 2>&1
wait "$host_pid"
check sorties "$LOG/sortie.log" "\[sortie\] finished .*done=10 .*stuck=0 .*falls=0"
check sorties-host "$LOG/crawl.log" "\[hatch\] approved=\[.*:20\]"

# Two peers: host stays, client steps outside; the host must see it outside.
timeout 60 "$GODOT" --headless --path . -- --test-range --host --quit-after=10 > "$LOG/host.log" 2>&1 &
host_pid=$!
sleep 2
timeout 60 "$GODOT" --headless --path . -- --test-range --join=127.0.0.1 --bot-exit --quit-after=14 > "$LOG/client.log" 2>&1
wait "$host_pid"
check two-peers "$LOG/host.log" "\[report\].*players=\[.*,.*\(outside, warmth"

# Two peers again: the client quits first and reports how smoothly it saw the crawler.
timeout 60 "$GODOT" --headless --path . -- --test-range --host --quick-start --bot-drive --quit-after=14 > "$LOG/host2.log" 2>&1 &
host_pid=$!
sleep 2
timeout 60 "$GODOT" --headless --path . -- --test-range --join=127.0.0.1 --bot-breaker --quit-after=8 > "$LOG/client2.log" 2>&1
wait "$host_pid"
check client-smoothing "$LOG/client2.log" "\[smooth\].*received=[1-9]"
check breaker-from-client "$LOG/host2.log" "\[systems\] peer=1 .*fuse_trips=1"

# Cargo: a loose crate slides when the crawler brakes hard; the tied-down one stays.
timeout 60 "$GODOT" --headless --path . -- --test-range --host --quick-start --bot-brake --quit-after=12 > "$LOG/brake.log" 2>&1
check cargo-slides "$LOG/brake.log" "\[cargo\] peer=1 .*secured=1 .*loose_slide_max=([1-9]|0\.[5-9])"

# Cargo: the crawler creeps along, the client (100 ms jitter) fetches 2 cans from outside and pours them in.
timeout 120 "$GODOT" --headless --path . -- --test-range --host --quick-start --bot-crawl --quit-after=50 > "$LOG/carry-host.log" 2>&1 &
host_pid=$!
sleep 2
timeout 120 "$GODOT" --headless --path . -- --test-range --join=127.0.0.1 --bot-carry=2 --sim-jitter=100 --quit-after=45 > "$LOG/carry.log" 2>&1
wait "$host_pid"
check carry "$LOG/carry.log" "\[carry\] finished .*done=2 .*stuck=0"
check carry-poured "$LOG/carry-host.log" "\[cargo\] peer=1 .*fallen=0 .*secured=3 poured=40"

# Rescue: the host carries a frozen client to the stove and it thaws them.
timeout 60 "$GODOT" --headless --path . -- --test-range --host --quick-start --bot-rescue --quit-after=25 > "$LOG/rescue.log" 2>&1 &
host_pid=$!
sleep 2
timeout 60 "$GODOT" --headless --path . -- --test-range --join=127.0.0.1 --quit-after=30 > "$LOG/rescue-client.log" 2>&1
wait "$host_pid"
check rescue "$LOG/rescue.log" "\[rescue\] carried to the stove, thawed [0-5]\.[0-9] s"

# Region loot becomes real cargo, on the client too, and none of it falls through the ground.
timeout 120 "$GODOT" --headless --path . -- --host --region --quick-start --quit-after=16 > "$LOG/loot-host.log" 2>&1 &
host_pid=$!
sleep 3
timeout 120 "$GODOT" --headless --path . -- --region --join=127.0.0.1 --quit-after=10 > "$LOG/loot-client.log" 2>&1
wait "$host_pid"
check loot-spawned "$LOG/loot-host.log" "\[cargo\] spawned [1-9][0-9]* loot items"
check loot-on-client "$LOG/loot-client.log" "\[cargo\] peer=[0-9]+ items=[1-9][0-9]+ fallen=0"

# No refuelling: full throttle until the tank runs dry, then the crew freezes.
# 10x game speed: about 20 game minutes in 2 real minutes. No Світлоїди here:
# this measures fuel alone.
timeout 400 "$GODOT" --headless --path . -- --test-range --host --quick-start --bot-drive --no-threats --time-scale=10 --quit-on-result --quit-after=1800 > "$LOG/stall.log" 2>&1
check stall-time "$LOG/stall.log" "fuel ran out at (4[2-9][0-9]|[5-6][0-9][0-9]|7[0-7][0-9]) s"
check crew-freezes "$LOG/stall.log" "\[session\] peer=1 phase=RESULT .*victory=false"

# Default world: the bare landscape. The bot drives the main road on the baked terrain.
timeout 90 "$GODOT" --headless --path . -- --host --quick-start --bot-evac --quit-after=45 > "$LOG/region.log" 2>&1
check landscape-default "$LOG/region.log" "^\[region\] coastal_shelf landscape "
check station-built "$LOG/region.log" "^\[station\] .* built at .* lights=[1-9][0-9] colliders=[1-9][0-9]+"
check region-drive "$LOG/region.log" "^\[region\] peer=1 progress=(2[5-9][0-9]|[3-9][0-9]{2}|[0-9]{4,}) m"
check region-grounded "$LOG/region.log" "\[report\].*grounded=true"

# Seeded map: the client rebuilds exactly the host's plan from the seed alone,
# and a new match gets a new seed.
timeout 60 "$GODOT" --headless --path . -- --test-range --host --seed=42 --quick-start --bot-evac --bot-restart --quit-after=40 > "$LOG/seed-host.log" 2>&1 &
host_pid=$!
sleep 2
timeout 60 "$GODOT" --headless --path . -- --test-range --join=127.0.0.1 --quit-after=10 > "$LOG/seed-client.log" 2>&1
wait "$host_pid"
check seed-host "$LOG/seed-host.log" "^\[run\] peer=1 plans=2 seed=43 "
check seed-client "$LOG/seed-client.log" "^\[run\] peer=[0-9]+ plans=1 seed=42 "
host_plan="$(grep -m1 '^\[map\] peer=1 seed=42 ' "$LOG/seed-host.log" | sed 's/^\[map\] peer=[0-9]* //')"
client_plan="$(grep -m1 '^\[map\] peer=[0-9]* seed=42 ' "$LOG/seed-client.log" | sed 's/^\[map\] peer=[0-9]* //')"
if [ -n "$host_plan" ] && [ "$host_plan" = "$client_plan" ]; then
	echo "ok   seed-same-plan"
else
	echo "FAIL seed-same-plan: host='$host_plan' client='$client_plan'"; fail=1
fi

# Locations: a client lays out the same loot as the host from the seed.
timeout 60 "$GODOT" --headless --path . -- --host --region --seed=5 --quit-after=14 > "$LOG/loot-host.log" 2>&1 &
host_pid=$!
sleep 3
timeout 60 "$GODOT" --headless --path . -- --join=127.0.0.1 --region --quit-after=8 > "$LOG/loot-client.log" 2>&1
wait "$host_pid"
host_loot="$(grep -m1 '^\[loot\] peer=1 seed=5 ' "$LOG/loot-host.log" | sed 's/^\[loot\] peer=[0-9]* //')"
client_loot="$(grep -m1 '^\[loot\] peer=[0-9]* seed=5 ' "$LOG/loot-client.log" | sed 's/^\[loot\] peer=[0-9]* //')"
if [ -n "$host_loot" ] && [ "$host_loot" = "$client_loot" ]; then
	echo "ok   loot-same-layout"
else
	echo "FAIL loot-same-layout: host='$host_loot' client='$client_loot'"; fail=1
fi
check region-locations "$LOG/loot-host.log" "^\[loot\] peer=1 seed=5 slots=10 spots=[1-9][0-9]* filled=[1-9]"

# M5 Світлоїди. Nobody aims the beam: an eater from behind feeds on the hull.
timeout 60 "$GODOT" --headless --path . -- --test-range --host --quick-start --threat-now --quit-after=25 > "$LOG/eater.log" 2>&1
check eater-feeds-on-hull "$LOG/eater.log" "\[threat\] peer=1 .*spawned=1 banished=0 hull_drained=0\.[3-9]"

# A client navigator turns the searchlight on it and it dissolves; the client sees it too.
timeout 60 "$GODOT" --headless --path . -- --test-range --host --quick-start --threat-now --quit-after=30 > "$LOG/beam-host.log" 2>&1 &
host_pid=$!
sleep 2
timeout 60 "$GODOT" --headless --path . -- --test-range --join=127.0.0.1 --bot-navigator --quit-after=24 > "$LOG/beam-client.log" 2>&1
wait "$host_pid"
check beam-banishes "$LOG/beam-host.log" "\[threat\] peer=1 .*banished=[1-9][0-9]* hull_drained=0\.[0-2]"
check cpu-budget "$LOG/beam-host.log" "\[perf\] peer=1 .*process_ms_p50=[0-4]\.[0-9]+ .*physics_ms_p50=[0-4]\."
check eater-on-client "$LOG/beam-client.log" "\[threat\] peer=[0-9]+ alive=[0-9] seen_max=[1-9]"

# A player outside holds an eater off with a flare.
timeout 60 "$GODOT" --headless --path . -- --test-range --host --quick-start --threat-now --bot-flare --quit-after=30 > "$LOG/flare.log" 2>&1
check flare-holds-off "$LOG/flare.log" "\[threat\] peer=1 .*crew_drained=0\.0 flares_lit=1 fled_from_flare=[1-9]"

# Late in the night the blizzard closes in.
timeout 60 "$GODOT" --headless --path . -- --test-range --host --quick-start --weather-at=700 --quit-after=4 > "$LOG/weather.log" 2>&1
check blizzard-late "$LOG/weather.log" "\[weather\] peer=1 stage=blizzard visibility=[2-5][0-9] "

# Hull: ramming an ice block dents it; a client patches it with scrap at the workbench.
timeout 90 "$GODOT" --headless --path . -- --test-range --host --quick-start --bot-ram --quit-after=40 > "$LOG/ram-host.log" 2>&1 &
host_pid=$!
sleep 2
timeout 90 "$GODOT" --headless --path . -- --test-range --join=127.0.0.1 --bot-repair --quit-after=34 > "$LOG/ram-client.log" 2>&1
wait "$host_pid"
check ram-damage "$LOG/ram-host.log" "^\[hull\] impact at [0-9.]+ m/s lost: -[3-5][0-9]%"
check scrap-repair "$LOG/ram-host.log" "\[hull\] peer=1 integrity=[7-9][0-9] impacts=1 repairs=1"
check no-false-impacts "$LOG/brake.log" "\[hull\] peer=1 integrity=100 impacts=0"

# Windshield: an iced-over windshield; a client goes out and scrapes it clear from the cab step.
timeout 90 "$GODOT" --headless --path . -- --test-range --host --quick-start --frost-now --quit-after=40 > "$LOG/frost-host.log" 2>&1 &
host_pid=$!
sleep 2
timeout 90 "$GODOT" --headless --path . -- --test-range --join=127.0.0.1 --bot-scrape --quit-after=34 > "$LOG/frost-client.log" 2>&1
wait "$host_pid"
check scrape-clears "$LOG/frost-host.log" "\[windshield\] peer=1 frost=0\.0[0-9] scraped_s=[1-9]\."
check scrape-back-inside "$LOG/frost-client.log" "\[scrape-bot\] back inside"

# White-out: the world shrinks to ~10 m; a navigator finds the road pole's reflector with the beam.
timeout 90 "$GODOT" --headless --path . -- --host --quick-start --road-start=400 --weather-at=610 --bot-poles --quit-after=10 > "$LOG/whiteout.log" 2>&1
check whiteout "$LOG/whiteout.log" "\[weather\] peer=1 stage=blizzard visibility=1[0-9] .*whiteout=1\.00"
check poles-planted "$LOG/whiteout.log" "^\[poles\] [3-9][0-9]{2} along the main road"
check pole-in-beam "$LOG/whiteout.log" "\[poles\] peer=1 count=[0-9]+ lit=[1-9]"

exit "$fail"
