#!/bin/bash
# The encrypted area on the server that holds all of the app's data and backups.
# Its key is never stored on the server: the office's Mac sends it over Tailscale each
# time the area is opened, from the macOS keychain. So a copy of the server's disk (a
# snapshot, a replaced drive, a server handed to the next customer) shows only scrambled data.
# While the area is open, the running server can read it; that is the limit of this protection.
#
#   vault.sh create   key on stdin, once: makes the 20 GB area and opens it
#   vault.sh open     key on stdin: opens the area and starts the app
#   vault.sh close    stops the app and locks the area
#   vault.sh status   prints "open" or "locked"
set -euo pipefail
HOME_DIR=/opt/family-office
IMAGE_FILE=$HOME_DIR/vault.img
MOUNT=$HOME_DIR/vault
NAME=family-office-vault
SIZE=${SIZE:-20G}

start_app() { docker compose -f $HOME_DIR/compose.yml up -d; }

case "${1:-}" in
  create)
    [ -e "$IMAGE_FILE" ] && { echo "The encrypted area already exists"; exit 1; }
    KEY=$(cat)
    [ ${#KEY} -ge 32 ] || { echo "The key must be at least 32 characters"; exit 1; }
    fallocate -l "$SIZE" "$IMAGE_FILE"
    chmod 600 "$IMAGE_FILE"
    printf '%s' "$KEY" | cryptsetup luksFormat --batch-mode --type luks2 --key-file - "$IMAGE_FILE"
    printf '%s' "$KEY" | cryptsetup open --key-file - "$IMAGE_FILE" $NAME
    mkfs.ext4 -q /dev/mapper/$NAME
    mount /dev/mapper/$NAME "$MOUNT"
    mkdir -p "$MOUNT/data/documents" "$MOUNT/backups"
    chown -R 1000:1000 "$MOUNT/data"      # the app runs as the image's user "node" (uid 1000)
    chmod 700 "$MOUNT/data" "$MOUNT/backups"
    start_app
    echo "Encrypted area made and opened; the app is running"
    ;;
  open)
    if mountpoint -q "$MOUNT"; then echo "Already open"; start_app; exit 0; fi
    cryptsetup status $NAME >/dev/null 2>&1 || cryptsetup open --key-file - "$IMAGE_FILE" $NAME
    mount /dev/mapper/$NAME "$MOUNT"
    start_app
    echo "Opened; the app is running"
    ;;
  close)
    docker compose -f $HOME_DIR/compose.yml down || true
    mountpoint -q "$MOUNT" && umount "$MOUNT"
    cryptsetup status $NAME >/dev/null 2>&1 && cryptsetup close $NAME
    echo "Locked"
    ;;
  status)
    mountpoint -q "$MOUNT" && echo open || echo locked
    ;;
  *)
    echo "Use: vault.sh create|open|close|status"; exit 1
    ;;
esac
