#!/bin/bash
# Sets up the family office app on a fresh Ubuntu 24.04 server (a small cloud server such as Hetzner CX33).
# The model does not run here: the app sends documents over the private network to Ollama on
# the office's own computer, and they wait in the queue while that computer is asleep.
#
# Run as root, once:   bash setup.sh <model-computer-name>
#   <model-computer-name>  the Tailscale name of the computer that runs Ollama,
#                          for example macbook-pro.tailf507de.ts.net
#
# Afterwards nothing on this server is reachable from the internet. People reach the app at
# https://<this server's Tailscale name>, only from devices in the office's private network,
# and you log in to the server with `tailscale ssh root@<name>` instead of a password.
# The app's data lives in an encrypted area whose key stays on the office's Mac (vault.sh);
# the app starts once the Mac has opened that area (README, step 3).
set -euo pipefail

MODEL_HOST="${1:?Give the Tailscale name of the computer that runs Ollama}"
MODEL="${MODEL:-qwen3.8:27b-q8_0}"            # the same Ollama tag as on the Mac and the Azure VM
IMAGE="${IMAGE:-ghcr.io/hamzabass16/family-office-app:latest}"
HOME_DIR=/opt/family-office

echo "1/6 Security updates, installed automatically from now on"
export DEBIAN_FRONTEND=noninteractive
apt-get update -q
apt-get upgrade -yq
apt-get install -yq unattended-upgrades ufw sqlite3 docker.io docker-compose-v2 curl cryptsetup clamav
dpkg-reconfigure -f noninteractive unattended-upgrades

echo "2/6 Tailscale. Open the link it prints and sign in with the office's personal Tailscale account"
command -v tailscale >/dev/null || curl -fsSL https://tailscale.com/install.sh | sh
tailscale up --ssh
TS_NAME=$(tailscale status --json | python3 -c "import json,sys;print(json.load(sys.stdin)['Self']['DNSName'].rstrip('.'))")
echo "This server is $TS_NAME"

echo "3/6 Firewall: nothing in from the internet, everything in over Tailscale"
# Tailscale is up at this point, so closing the public SSH port cannot lock you out.
# If it ever does, the hosting company's browser console (Hetzner: Console in the Cloud Console) still reaches the server.
ufw --force reset
ufw default deny incoming
ufw default allow outgoing
ufw allow in on tailscale0
ufw allow 41641/udp comment 'Tailscale direct connections'
ufw --force enable

echo "4/6 The app, listening on this server only, its data in the encrypted area"
mkdir -p "$HOME_DIR/vault"
chmod 000 "$HOME_DIR/vault"
chattr +i "$HOME_DIR/vault"    # while the area is locked, nothing can be written to the plain disk underneath
install -m 700 "$(dirname "$0")/vault.sh" "$HOME_DIR/vault.sh"
install -m 700 "$(dirname "$0")/offload.sh" "$HOME_DIR/offload.sh"
cat > "$HOME_DIR/compose.yml" <<YML
services:
  app:
    image: $IMAGE
    # Host network: the app listens on 127.0.0.1 only and can reach the model over Tailscale
    network_mode: host
    environment:
      HOST: 127.0.0.1
      PORT: "4310"
      AUTH: local
      DEMO_DATA: "off"
      ALLOWED_HOSTS: $TS_NAME
      EXTRACTION_BASE_URL: http://$MODEL_HOST:11434/v1
      EXTRACTION_MODEL: $MODEL
    volumes:
      # Refuses to start if the encrypted area is not open, instead of writing to the plain disk
      - type: bind
        source: $HOME_DIR/vault/data
        target: /data
        bind:
          create_host_path: false
    restart: unless-stopped
YML
docker pull -q "$IMAGE"

echo "5/6 Private HTTPS address for the app"
tailscale serve --bg --https=443 http://127.0.0.1:4310

echo "6/6 Nightly at 03:00: backup, virus scan of the documents, then the newest app version"
install -m 700 "$(dirname "$0")/backup.sh" "$HOME_DIR/backup.sh"
systemctl enable --now clamav-freshclam
cat > /etc/cron.d/family-office <<CRON
0 3 * * * root mountpoint -q $HOME_DIR/vault && $HOME_DIR/backup.sh && clamscan -r -i --no-summary $HOME_DIR/vault/data/documents >> /var/log/family-office-scan.log; docker compose -f $HOME_DIR/compose.yml pull -q && mountpoint -q $HOME_DIR/vault && docker compose -f $HOME_DIR/compose.yml up -d
CRON

echo
echo "Done. Next, from the Mac: make the encrypted area (README, step 3). Then the app is at"
echo "https://$TS_NAME, only from devices in your Tailscale network."
echo "It reads documents with $MODEL at http://$MODEL_HOST:11434 whenever that computer is online."
