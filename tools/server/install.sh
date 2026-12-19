#!/bin/bash
# Installs (or reinstalls) the BulletMan dedicated server on a fresh Ubuntu cloud server.
# Run as root. Paste into the cloud provider's "user data" box when creating the server,
# or run it in the server's console:
#   curl -fsSL https://raw.githubusercontent.com/joewright329/bulletman/main/tools/server/install.sh | bash
# Options (environment): BM_NAME="BulletMan Sydney"  BM_PASSWORD=""  BM_PORT=24680
#
# What it sets up:
#   /opt/bulletman            the server build (from the newest GitHub release), server.cfg, status.json
#   bulletman.service         runs it, and restarts it within 5 s if it ever stops or crashes
#   bulletman-update.timer    every 10 minutes: installs a newer release when nobody is playing,
#                             and restarts a long-running server once a day while it's empty
#   firewall                  opens UDP 24680 (game) and 24690 (the Join screen's match list)
set -euo pipefail
REPO="${BM_REPO:-joewright329/bulletman}"
NAME="${BM_NAME:-BulletMan Sydney}"
PASSWORD="${BM_PASSWORD:-}"
PORT="${BM_PORT:-24680}"
DIR=/opt/bulletman
RAW="https://raw.githubusercontent.com/$REPO/main/tools/server"

echo "== BulletMan server install =="
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq curl unzip ca-certificates >/dev/null

id bulletman >/dev/null 2>&1 || useradd --system --home "$DIR" --shell /usr/sbin/nologin bulletman
mkdir -p "$DIR"

# Settings (kept on reinstall).
if [ ! -f "$DIR/server.cfg" ]; then
cat > "$DIR/server.cfg" <<CFG
; BulletMan server settings. After changing this: systemctl restart bulletman
[server]
name="$NAME"
port=$PORT
password="$PASSWORD"

[match]
; quick (every mode), team, ffa, or custom (the party leader picks everything)
playlist="quick"
; after each match: vote (everyone votes on the next one), lobby, or again
after_match="vote"
bot_fill=true
; bots fill up to this many players
fill_to=4
bot_skill="normal"
CFG
fi

curl -fsSL "$RAW/bulletman-update" -o /usr/local/bin/bulletman-update
chmod +x /usr/local/bin/bulletman-update
BM_REPO="$REPO" /usr/local/bin/bulletman-update --force

cat > /etc/systemd/system/bulletman.service <<UNIT
[Unit]
Description=BulletMan dedicated game server
After=network-online.target
Wants=network-online.target

[Service]
User=bulletman
WorkingDirectory=$DIR
ExecStart=$DIR/BulletMan.x86_64 --headless
Restart=always
RestartSec=5
Nice=-5
MemoryMax=900M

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
systemctl enable --now bulletman.service bulletman-update.timer
systemctl restart bulletman.service

if command -v ufw >/dev/null 2>&1; then
	ufw allow "$PORT/udp" >/dev/null || true
	ufw allow "$((PORT + 10))/udp" >/dev/null || true
fi

sleep 5
IP="$(curl -fsS -4 https://api.ipify.org 2>/dev/null || hostname -I | awk '{print $1}')"
echo
if systemctl is-active --quiet bulletman; then
	echo "== BulletMan server is running =="
else
	echo "== The server didn't start: see  journalctl -u bulletman -n 50 =="
fi
echo "Address for the game: $IP:$PORT"
echo "Logs:     journalctl -u bulletman -f"
echo "Settings: nano $DIR/server.cfg   then   systemctl restart bulletman"
