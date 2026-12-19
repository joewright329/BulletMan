#!/bin/bash
# Lag test: a bot host (with fill bots) and joiner bots that connect through
# tools/lag_relay.py, so the joiners play with a bad connection.
#   tools/lag_test.sh NAME PING_MS LOSS_PERCENT JITTER_MS MAP MODE SECONDS [JOINERS]
#   PORT=25000 tools/lag_test.sh t200 200 5 30 casino team_deathmatch 100
# RELAY_ARGS="--outage 45:57" cuts the joiners off for 12 s (a Wi-Fi drop, to test rejoining).
# NET_DEBUG=1 prints each turned-down shot. Logs go to /tmp/lag/NAME. The host's report ends
# with a "net audit" line: how many joiner hits were believed, and why any were turned down.
NAME=$1; PING=$2; LOSS=$3; JIT=$4; MAP=$5; MODE=$6; SECS=$7; J=${8:-2}; PORT=${PORT:-25000}
D=/tmp/lag/$NAME; mkdir -p $D; cd "$(dirname "$0")/.."
python3 tools/lag_relay.py --listen $((PORT+1)) --host 127.0.0.1:$PORT --ping $PING --loss $LOSS --jitter $JIT $RELAY_ARGS > $D/relay.log 2>&1 &
R=$!
godot --headless -- --host --bot --bot-fill --fill-to=4 --bot-time=$SECS --kills=0 --lobby-wait=6 --port=$PORT --map=$MAP --mode=$MODE --name=Host > $D/host.log 2>&1 &
H=$!
sleep 2
for i in $(seq 1 $J); do
  godot --headless -- --join=127.0.0.1:$((PORT+1)) --bot --bot-time=$((SECS-4)) --name=Guest$i > $D/guest$i.log 2>&1 &
done
wait $H
sleep 3; kill $R 2>/dev/null; wait 2>/dev/null
grep -h -A2 "BOT REPORT" $D/*.log | grep -v "^--"; grep -h "net audit" $D/host.log; grep -h "SCRIPT ERROR\|ERROR:" $D/*.log | sort | uniq -c | sort -rn | head -5
