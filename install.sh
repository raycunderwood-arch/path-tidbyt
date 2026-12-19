#!/usr/bin/env bash
# Installs the PATH-trains Tidbyt updater on a Linux server (Ubuntu/Debian, systemd).
# It pushes fresh PATH times to your Tidbyt every 20 seconds.
#
# Usage (as root):
#   curl -fsSL https://raw.githubusercontent.com/raycunderwood-arch/path-tidbyt/main/install.sh | TIDBYT_API_TOKEN='your-key' bash
#
# Optional: TIDBYT_DEVICE_ID (defaults to the one below), INTERVAL (seconds, default 20).
# Re-running it is safe: it just updates everything in place.
# To uninstall:  systemctl disable --now path-tidbyt.timer && rm -rf /opt/path-tidbyt /etc/path-tidbyt.env /etc/systemd/system/path-tidbyt.*
set -euo pipefail

PIXLET_VERSION="0.34.0"
REPO_RAW="https://raw.githubusercontent.com/raycunderwood-arch/path-tidbyt/main"
DEVICE_ID="${TIDBYT_DEVICE_ID:-vacuously-internal-unlimited-serval-53d}"
INTERVAL="${INTERVAL:-20}"
APP_DIR=/opt/path-tidbyt

if [ "$(id -u)" -ne 0 ]; then
  echo "Please run as root (or put 'sudo' before 'bash' in the command)." >&2
  exit 1
fi

# Keep only characters a Tidbyt key can contain (drops stray spaces/newlines from pasting).
TOKEN="$(printf '%s' "${TIDBYT_API_TOKEN:-}" | LC_ALL=C tr -cd 'A-Za-z0-9._-')"
if [ -z "$TOKEN" ] && [ -f /etc/path-tidbyt.env ]; then
  echo "No TIDBYT_API_TOKEN given; keeping the key already saved in /etc/path-tidbyt.env"
elif [ "${#TOKEN}" -lt 100 ]; then
  echo "TIDBYT_API_TOKEN is missing or too short (${#TOKEN} characters). Paste the full key from the Tidbyt app." >&2
  exit 1
else
  umask 077
  printf 'TIDBYT_API_TOKEN=%s\nTIDBYT_DEVICE_ID=%s\n' "$TOKEN" "$DEVICE_ID" > /etc/path-tidbyt.env
  chmod 600 /etc/path-tidbyt.env
  umask 022
fi

command -v curl >/dev/null || { apt-get update -qq && apt-get install -y -qq curl; }

case "$(uname -m)" in
  x86_64|amd64) ARCH=amd64 ;;
  aarch64|arm64) ARCH=arm64 ;;
  *) echo "Unsupported CPU: $(uname -m)" >&2; exit 1 ;;
esac

echo "Installing pixlet ${PIXLET_VERSION} (${ARCH})..."
mkdir -p "$APP_DIR"
curl -fsSL "https://github.com/tidbyt/pixlet/releases/download/v${PIXLET_VERSION}/pixlet_${PIXLET_VERSION}_linux_${ARCH}.tar.gz" \
  | tar xz -C "$APP_DIR" pixlet
chmod 755 "$APP_DIR/pixlet"

echo "Fetching the app..."
curl -fsSL "$REPO_RAW/path_trains.star" -o "$APP_DIR/path_trains.star"
curl -fsSL "$REPO_RAW/push.sh" -o "$APP_DIR/push.sh"

cat > "$APP_DIR/run.sh" <<'EOF'
#!/usr/bin/env bash
# Run by path-tidbyt.timer. Keeps the app (path_trains.star) and the push script (push.sh)
# in step with the GitHub repo (checked every 10 minutes, keeping the last good copy), then
# runs push.sh. Changes to either file in the repo reach this server without logging in.
set -euo pipefail
APP_DIR=/opt/path-tidbyt
WORK="${STATE_DIRECTORY:-/tmp}"
REPO_RAW=https://raw.githubusercontent.com/raycunderwood-arch/path-tidbyt/main
for f in path_trains.star push.sh; do
  if [ ! -f "$WORK/$f" ] || [ -n "$(find "$WORK/$f" -mmin +10)" ]; then
    if curl -fsSL --max-time 10 "$REPO_RAW/$f" -o "$WORK/$f.new" && [ -s "$WORK/$f.new" ]; then
      mv "$WORK/$f.new" "$WORK/$f"
    else
      rm -f "$WORK/$f.new"
      if [ ! -f "$WORK/$f" ] && [ -f "$APP_DIR/$f" ]; then cp "$APP_DIR/$f" "$WORK/$f"; fi
    fi
  fi
done
if [ -f "$WORK/push.sh" ]; then
  exec bash "$WORK/push.sh"
fi
# Fallback if push.sh was never fetched: render and push once.
"$APP_DIR/pixlet" render "$WORK/path_trains.star" -o "$WORK/path.webp"
"$APP_DIR/pixlet" push --api-token "$TIDBYT_API_TOKEN" --installation-id pathtrains "$TIDBYT_DEVICE_ID" "$WORK/path.webp"
EOF
chmod 755 "$APP_DIR/run.sh"

cat > /etc/systemd/system/path-tidbyt.service <<EOF
[Unit]
Description=Push PATH train times to Tidbyt
Wants=network-online.target
After=network-online.target

[Service]
Type=oneshot
EnvironmentFile=/etc/path-tidbyt.env
ExecStart=$APP_DIR/run.sh
TimeoutStartSec=50
DynamicUser=yes
StateDirectory=path-tidbyt
Environment=HOME=/var/lib/path-tidbyt
Nice=10
EOF

cat > /etc/systemd/system/path-tidbyt.timer <<EOF
[Unit]
Description=Push PATH train times to Tidbyt every ${INTERVAL}s

[Timer]
OnBootSec=30
OnUnitActiveSec=${INTERVAL}
AccuracySec=1

[Install]
WantedBy=timers.target
EOF

# Drop cached copies so the next run uses what was just installed.
rm -f /var/lib/private/path-tidbyt/path_trains.star /var/lib/private/path-tidbyt/push.sh
systemctl daemon-reload
systemctl enable --now path-tidbyt.timer >/dev/null
echo "Running a first push..."
if systemctl start path-tidbyt.service; then
  echo
  echo "Done! Your Tidbyt now updates every ${INTERVAL} seconds."
  echo "Check on it any time with:  systemctl status path-tidbyt.timer   or   journalctl -u path-tidbyt -n 20"
else
  echo
  echo "The first push failed. Details:" >&2
  journalctl -u path-tidbyt -n 15 --no-pager >&2
  exit 1
fi
