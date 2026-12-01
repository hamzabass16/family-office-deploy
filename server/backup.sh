#!/bin/bash
# Nightly backup of the app's data on the server, inside the encrypted area, the same way the Mac does it:
# the database is copied with SQLite's own backup command (safe while the app runs) and
# checked, documents are hard links to the previous backup, and the newest 30 are kept.
# The office's Mac pulls the newest one each day (pull-from-server.sh) and keeps its
# encrypted copy in Google Drive as before.
set -euo pipefail
DATA=/opt/family-office/vault/data
DEST=/opt/family-office/vault/backups
KEEP=30
STAMP=$(date +%Y-%m-%d_%H%M)
[ -f "$DATA/family-office.db" ] || { echo "No database yet, nothing to back up"; exit 0; }

PREV=$(ls -d "$DEST"/20* 2>/dev/null | grep -v '\.partial$' | tail -1 || true)
NEW="$DEST/$STAMP.partial"
rm -rf "$NEW"; mkdir -p "$NEW"
rsync -a --exclude 'family-office.db' --exclude 'family-office.db-*' ${PREV:+--link-dest="$PREV"} "$DATA/" "$NEW/"
sqlite3 "$DATA/family-office.db" ".backup '$NEW/family-office.db'"
[ "$(sqlite3 "$NEW/family-office.db" 'pragma integrity_check')" = "ok" ] || { echo "Backup database failed its check"; exit 1; }
mv "$NEW" "$DEST/$STAMP"
ln -sfn "$DEST/$STAMP" "$DEST/latest"
echo "Backed up to $DEST/$STAMP"

ls -d "$DEST"/20* | grep -v '\.partial$' | head -n -"$KEEP" | xargs -r rm -rf
