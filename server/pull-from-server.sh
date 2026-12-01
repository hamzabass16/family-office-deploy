#!/bin/zsh
# Runs on the office's Mac at the start of its daily job. Three things, in order:
#   1. Opens the server's encrypted area if it is locked (after a restart), with the key
#      from the macOS keychain item "FamilyOfficeVault", so the app comes back up.
#   2. Copies the server's newest backup into ~/FamilyOfficeData, so the Mac's backup.sh and
#      offsite.sh keep the dated copies and the encrypted copy in Google Drive.
#      Original documents are only ever added here, never deleted.
#   3. Tells the server which original documents the Mac now holds; the server removes
#      those it has finished reading (offload.sh). So the PDFs end up only on the Mac.
#   ./pull-from-server.sh <server's Tailscale name>
# Skips quietly when the server cannot be reached (for example, away from Wi-Fi).
set -e
SERVER="${1:?Give the server's Tailscale name}"
DATA="$HOME/FamilyOfficeData"
TS=/Applications/Tailscale.app/Contents/MacOS/Tailscale
$TS ping -c 1 --timeout 5s "$SERVER" >/dev/null 2>&1 || { echo "Server not reachable, skipping"; exit 0; }

if [[ "$($TS ssh root@$SERVER /opt/family-office/vault.sh status)" == locked ]]; then
  security find-generic-password -s FamilyOfficeVault -w | $TS ssh root@$SERVER /opt/family-office/vault.sh open
fi

mkdir -p "$DATA/documents"; chmod 700 "$DATA"
LATEST=/opt/family-office/vault/backups/latest
rsync -a --delete --exclude documents -e "$TS ssh" "root@$SERVER:$LATEST/" "$DATA/"
rsync -a -e "$TS ssh" "root@$SERVER:$LATEST/documents/" "$DATA/documents/"
echo "Copied the server's newest backup into $DATA"

ls "$DATA/documents" | sed -n 's/^\([a-f0-9]\{64\}\)\.pdf$/\1/p' | $TS ssh root@$SERVER /opt/family-office/offload.sh
