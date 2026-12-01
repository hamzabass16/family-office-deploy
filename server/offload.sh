#!/bin/bash
# Removes original documents from the server once the office's Mac holds a copy.
# The Mac sends, on stdin, the hashes of the PDFs it now has (pull-from-server.sh does this).
# Only documents that have been read are removed: the PDF, the text of its pages and the
# model's answer, from the live data and from the server's own backups. The figures the app
# took from them, and a short excerpt, stay in the database.
set -euo pipefail
VAULT=/opt/family-office/vault
mountpoint -q "$VAULT" || { echo "Encrypted area is locked, nothing to do"; exit 0; }
DOCS=$VAULT/data/documents
removed=0
while read -r hash; do
  [[ "$hash" =~ ^[a-f0-9]{64}$ ]] || continue
  [ -f "$DOCS/$hash.pdf" ] && [ -f "$DOCS/$hash.pages.json" ] || continue   # not read yet: keep it
  rm -f "$DOCS/$hash.pdf" "$DOCS/$hash.pages.json" "$DOCS/$hash.answer.json"
  rm -f "$VAULT"/backups/20*/documents/"$hash".pdf "$VAULT"/backups/20*/documents/"$hash".pages.json "$VAULT"/backups/20*/documents/"$hash".answer.json
  removed=$((removed + 1))
done
echo "Removed $removed original documents from the server; the Mac keeps them"
