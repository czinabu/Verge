#!/bin/bash
# Two-player online playtest against the official layout (compose.official.yaml):
# the account service plus the plaza, Ashfront and Frostline, each a program
# of its own, and two players, each a game of its own with its own save.
# See tools/online_playtest/README.md.
#
#   tools/online_playtest/run.sh [godot] [work dir]
#
# Exits 0 when every step of both players passed.
set -u
GODOT=${1:-${GODOT:-godot}}
WORK=${2:-/tmp/verge_playtest}
cd "$(dirname "$0")/../.."
# A non-loopback address, as a player elsewhere would reach the server.
HOST=$(hostname -I 2>/dev/null | awk '{print $1}')
HOST=${HOST:-127.0.0.1}
rm -rf "$WORK"; mkdir -p "$WORK"/{data,servers,logs,sync,home/Ana,home/Ben}
export ARES_SERVICE_KEY=$(openssl rand -hex 32)
PIDS=()
"$GODOT" --headless --path . -- --account-service --bind "*" --accounts "$WORK/data/accounts" \
	> "$WORK/logs/accounts.log" 2>&1 & PIDS+=($!)
sleep 5
port=24565
for world in plaza ashfront frostline; do
	"$GODOT" --headless --path . -- --server --only $world --port $port --accounts "$WORK/servers" \
		--account-url ws://127.0.0.1:24700 > "$WORK/logs/$world.log" 2>&1 & PIDS+=($!)
	port=$((port + 1))
done
# Every world loads its map before it listens.
for i in $(seq 120); do
	[ "$(grep -l "Server: running" "$WORK"/logs/{plaza,ashfront,frostline}.log 2>/dev/null | wc -l)" = 3 ] && break
	sleep 1
done
CERT="$WORK/servers/server_identity/server.crt"
CLIENTS=()
for p in "Ana Ben attacker" "Ben Ana target"; do
	set -- $p
	XDG_DATA_HOME="$WORK/home/$1" timeout 900 "$GODOT" --headless --path . res://tools/online_playtest/player.tscn -- \
		--name $1 --peer $2 --role $3 --host "$HOST" --cert "$CERT" --sync "$WORK/sync" \
		> "$WORK/logs/client_$1.log" 2>&1 & CLIENTS+=($!)
done
status=0
for pid in "${CLIENTS[@]}"; do wait "$pid" || status=1; done
grep -h "^STEP" "$WORK"/logs/client_*.log
kill "${PIDS[@]}" 2>/dev/null
wait 2>/dev/null
echo "Playtest $([ $status = 0 ] && echo passed || echo failed). Logs in $WORK/logs"
exit $status
