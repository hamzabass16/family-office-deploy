#!/bin/zsh
# Runs on the office's Mac, before its own daily backup. Copies the server's newest backup into
# ~/FamilyOfficeData, so the Mac's backup.sh and offsite.sh keep making the dated copies and the
# encrypted copy in Google Drive, now of the server's data.
#   ./pull-from-server.sh <server's Tailscale name>
# Skips quietly when the server cannot be reached (for example, away from Wi-Fi).
set -e
SERVER="${1:?Give the server's Tailscale name}"
DATA="$HOME/FamilyOfficeData"
TS=/Applications/Tailscale.app/Contents/MacOS/Tailscale
$TS ping -c 1 --timeout 5s "$SERVER" >/dev/null 2>&1 || { echo "Server not reachable, skipping"; exit 0; }
mkdir -p "$DATA"; chmod 700 "$DATA"
rsync -a --delete -e "$TS ssh" "root@$SERVER:/opt/family-office/backups/latest/" "$DATA/"
echo "Copied the server's newest backup into $DATA"
