#!/bin/bash
# weighoff-backup: nightly, integrity-checked snapshot of the Weigh Off database,
# kept locally on blackbox and copied to the NAS. Run as root by weighoff-backup.timer.
# Installed root-owned at /usr/local/sbin/weighoff-backup (NOT run from the git tree,
# which the weighoff user can write to).
set -euo pipefail

SRC=/opt/weigh-off-server/weighoff.db
LOCAL_DIR=/home/pete/backups/weigh-off
NAS_MOUNT=/mnt/puffin-cmms-backups
NAS_DIR=$NAS_MOUNT/weigh-off
LOCAL_KEEP_DAYS=14
NAS_KEEP_DAYS=90

STAMP=$(date +%F_%H%M)
NAME="weighoff-$STAMP.db"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

# 1. Consistent online snapshot via SQLite's backup API (safe while the app is writing),
#    then integrity-check the copy. Python stdlib only; no sqlite3 CLI needed.
python3 - "$SRC" "$TMP/$NAME" <<'PY'
import sqlite3, sys
src = sqlite3.connect(f"file:{sys.argv[1]}?mode=ro", uri=True)
dst = sqlite3.connect(sys.argv[2])
src.backup(dst)
result = dst.execute("PRAGMA integrity_check").fetchone()[0]
src.close()
dst.close()
if result != "ok":
    sys.exit(f"integrity_check failed: {result}")
PY
gzip -9 "$TMP/$NAME"

# 2. Local copy (fast restores), owned by pete like the rest of ~/backups
mkdir -p "$LOCAL_DIR"
cp "$TMP/$NAME.gz" "$LOCAL_DIR/"
chown -R pete:pete "$LOCAL_DIR"
find "$LOCAL_DIR" -name 'weighoff-*.db.gz' -mtime +"$LOCAL_KEEP_DAYS" -delete

# 3. NAS copy (survives losing blackbox; Hyper Backup takes it off-site).
#    Touch the path first to trigger an automount, then refuse to write if it isn't mounted,
#    so a dropped mount can't silently fill the local disk instead.
ls "$NAS_MOUNT" >/dev/null 2>&1 || true
if ! mountpoint -q "$NAS_MOUNT"; then
    echo "ERROR: $NAS_MOUNT is not mounted; local copy kept, NAS copy skipped" >&2
    exit 1
fi
mkdir -p "$NAS_DIR"
cp "$TMP/$NAME.gz" "$NAS_DIR/"
find "$NAS_DIR" -name 'weighoff-*.db.gz' -mtime +"$NAS_KEEP_DAYS" -delete

echo "Backup OK $NAME.gz ($(du -h "$TMP/$NAME.gz" | cut -f1)) -> $LOCAL_DIR, $NAS_DIR"
