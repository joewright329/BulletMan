#!/bin/bash
# Installs (or reinstalls) the BulletMan dedicated server on a fresh Ubuntu cloud server.
# Run as root. Paste into the cloud provider's "user data" box when creating the server,
# or run it in the server's console:
#   curl -fsSL https://raw.githubusercontent.com/joewright329/bulletman/main/tools/server/install.sh | bash
# Options (environment): BM_NAME="BulletMan Sydney"  BM_PASSWORD=""  BM_PORT=24680  BM_GAMES=2
#                        BM_MAX_PLAYERS=8 (people per game, 2 to 8)
#
# What it sets up:
#   /opt/bulletman              the server build (from the newest GitHub release)
#   /opt/bulletman/games/N/     game N's server.cfg and status.json (N = 1..BM_GAMES)
#   bulletman@N.service         runs game N on UDP port BM_PORT+N-1 (24680, 24681), and
#                               restarts it within 5 s if it ever stops or crashes
#   bulletman-update.timer      every 10 minutes: installs a newer release, restarting each game
#                               only once nobody is playing in it; and restarts a game that has
#                               run for over a day while it's empty
#   swap                        1 GB, so busy games can't run a 1 GB server out of memory
#   firewall                    opens the game ports and the Join screen's ports (game port + 10)
#
# Running it again is safe: settings are kept, and a server set up by the older one-game
# install (bulletman.service, /opt/bulletman/server.cfg) becomes game 1 with its settings.
set -euo pipefail
REPO="${BM_REPO:-joewright329/bulletman}"
NAME="${BM_NAME:-BulletMan Sydney}"
PASSWORD="${BM_PASSWORD:-}"
PORT="${BM_PORT:-24680}"
GAMES="${BM_GAMES:-2}"
MAXP="${BM_MAX_PLAYERS:-8}"
DIR=/opt/bulletman
RAW="https://raw.githubusercontent.com/$REPO/main/tools/server"

echo "== BulletMan server install ($GAMES games) =="
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq curl unzip ca-certificates >/dev/null

id bulletman >/dev/null 2>&1 || useradd --system --home "$DIR" --shell /usr/sbin/nologin bulletman
mkdir -p "$DIR/games"

# A server from the older one-game install: its settings become game 1's.
if [ -f /etc/systemd/system/bulletman.service ]; then
	echo "Moving the one-game server over to game 1"
	systemctl disable --now bulletman.service 2>/dev/null || true
	rm -f /etc/systemd/system/bulletman.service
	if [ -f "$DIR/server.cfg" ] && [ ! -f "$DIR/games/1/server.cfg" ]; then
		mkdir -p "$DIR/games/1"
		mv "$DIR/server.cfg" "$DIR/games/1/server.cfg"
		sed -i 's/systemctl restart bulletman$/systemctl restart bulletman@1/' "$DIR/games/1/server.cfg"
		if [ "$GAMES" -gt 1 ]; then sed -i "s/^name=\"$NAME\"\$/name=\"$NAME 1\"/" "$DIR/games/1/server.cfg"; fi
	fi
	rm -f "$DIR/status.json"
fi

# Each game's settings (kept on reinstall).
for N in $(seq 1 "$GAMES"); do
	G="$DIR/games/$N"
	mkdir -p "$G"
	GPORT=$((PORT + N - 1))
	if [ ! -f "$G/server.cfg" ]; then
		GNAME="$NAME"
		[ "$GAMES" -gt 1 ] && GNAME="$NAME $N"
		cat > "$G/server.cfg" <<CFG
; BulletMan game $N. After changing this: systemctl restart bulletman@$N
[server]
name="$GNAME"
port=$GPORT
password="$PASSWORD"
; people in one game: 2 to 8
max_players=$MAXP
status_file="$G/status.json"

[match]
; quick (every mode), team, ffa, or custom (the party leader picks everything)
playlist="quick"
; after each match: vote (everyone votes on the next one), lobby, or again
after_match="vote"
bot_fill=true
; bots fill up to this many players, 0 = every slot (the party leader can change it in the lobby)
bots_fill_to=0
bot_skill="normal"
CFG
	fi
	# Older settings files: each game writes its own status.json (the updater reads them).
	grep -q '^status_file=' "$G/server.cfg" || sed -i "/^\[server\]/a status_file=\"$G/status.json\"" "$G/server.cfg"
	grep -q '^max_players=' "$G/server.cfg" || sed -i "/^\[server\]/a max_players=$MAXP" "$G/server.cfg"
done

# Swap: a safety net for memory (each busy game uses about 180-250 MB).
if [ "$(swapon --noheadings | wc -l)" = "0" ] && [ ! -f /swapfile ]; then
	echo "Adding 1 GB of swap"
	if fallocate -l 1G /swapfile && chmod 600 /swapfile && mkswap /swapfile >/dev/null && swapon /swapfile; then
		grep -q '^/swapfile' /etc/fstab || echo '/swapfile none swap sw 0 0' >> /etc/fstab
		sysctl -q vm.swappiness=10 || true
		echo 'vm.swappiness=10' > /etc/sysctl.d/90-bulletman.conf
	else
		echo "Couldn't add swap (carrying on without it)"
		rm -f /swapfile
	fi
fi

curl -fsSL "$RAW/bulletman-update" -o /usr/local/bin/bulletman-update
chmod +x /usr/local/bin/bulletman-update
BM_REPO="$REPO" /usr/local/bin/bulletman-update --force --no-restart

cat > /etc/systemd/system/bulletman@.service <<UNIT
[Unit]
Description=BulletMan game server %i
After=network-online.target
Wants=network-online.target

[Service]
User=bulletman
WorkingDirectory=$DIR
ExecStart=$DIR/BulletMan.x86_64 --headless -- --config=$DIR/games/%i/server.cfg
Restart=always
RestartSec=5
Nice=-5
MemoryMax=450M

[Install]
WantedBy=multi-user.target
UNIT

cat > /etc/systemd/system/bulletman-update.service <<UNIT
[Unit]
Description=Update the BulletMan server when nobody is playing

[Service]
Type=oneshot
Environment=BM_REPO=$REPO
ExecStart=/usr/local/bin/bulletman-update
UNIT

cat > /etc/systemd/system/bulletman-update.timer <<UNIT
[Unit]
Description=Check for a new BulletMan server every 10 minutes

[Timer]
OnBootSec=3min
OnUnitActiveSec=10min

[Install]
WantedBy=timers.target
UNIT

chown -R bulletman:bulletman "$DIR"
systemctl daemon-reload
systemctl enable --now bulletman-update.timer
# Games past BM_GAMES from an earlier install with more games: stop them.
for U in $(systemctl list-units --plain --no-legend 'bulletman@*.service' | awk '{print $1}'); do
	N="${U#bulletman@}"; N="${N%.service}"
	if [ "$N" -gt "$GAMES" ] 2>/dev/null; then systemctl disable --now "$U" || true; fi
done
for N in $(seq 1 "$GAMES"); do
	systemctl enable "bulletman@$N.service" >/dev/null 2>&1
	systemctl restart "bulletman@$N.service"
done

if command -v ufw >/dev/null 2>&1; then
	LAST=$((PORT + GAMES - 1))
	ufw allow "$PORT:$LAST/udp" >/dev/null || true
	ufw allow "$((PORT + 10)):$((LAST + 10))/udp" >/dev/null || true
fi

sleep 5
IP="$(curl -fsS -4 https://api.ipify.org 2>/dev/null || hostname -I | awk '{print $1}')"
echo
for N in $(seq 1 "$GAMES"); do
	if systemctl is-active --quiet "bulletman@$N"; then
		echo "Game $N is running on $IP:$((PORT + N - 1))"
	else
		echo "Game $N didn't start: see  journalctl -u bulletman@$N -n 50"
	fi
done
echo "Address for the game: $IP"
echo "Logs:     journalctl -u 'bulletman@*' -f"
echo "Settings: nano $DIR/games/1/server.cfg   then   systemctl restart bulletman@1"
