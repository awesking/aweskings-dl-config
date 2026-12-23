#!/bin/sh
# aweskings-dl-config installer linux

# Optional overrides (set before the command):
#   DEADLOCK_GAMEINFO=/full/path/to/gameinfo.gi   skip auto-detection
#   DL_CONFIG_URL=https://...                     use a different download URL

set -eu

URL="${DL_CONFIG_URL:-https://raw.githubusercontent.com/awesking/aweskings-dl-config/main/.awks-config/gameinfo.gi}"
MARKER="// MY CUSTOM CONFIG - DO NOT REPLACE"
SIGNATURE="GameInfo"

say() { printf '%s\n' "$*"; }
die() { printf 'Error: %s\n' "$*" >&2; exit 1; }

command -v curl >/dev/null 2>&1 || die "curl is not installed (sudo pacman -S curl)."

# --- find the game file ------------------------------------------------------
find_target() {
    for root in \
        "$HOME/.local/share/Steam" \
        "$HOME/.steam/steam" \
        "$HOME/.var/app/com.valvesoftware.Steam/.local/share/Steam"; do
        [ -d "$root/steamapps" ] || continue
        printf '%s\n' "$root"
        if [ -f "$root/steamapps/libraryfolders.vdf" ]; then
            sed -n 's/^[[:space:]]*"path"[[:space:]]*"\(.*\)".*/\1/p' \
                "$root/steamapps/libraryfolders.vdf"
        fi
    done | while IFS= read -r lib; do
        f="$lib/steamapps/common/Deadlock/game/citadel/gameinfo.gi"
        if [ -f "$f" ]; then
            printf '%s\n' "$f"
            break
        fi
    done | head -n 1
}

TARGET="${DEADLOCK_GAMEINFO:-$(find_target)}"
[ -n "$TARGET" ] && [ -f "$TARGET" ] || die "Couldn't find Deadlock's gameinfo.gi.
Run again with the path set, for example:
  DEADLOCK_GAMEINFO=\$HOME/.local/share/Steam/steamapps/common/Deadlock/game/citadel/gameinfo.gi sh install.sh"
say "Game file: $TARGET"

grep -qi "$SIGNATURE" "$TARGET" || die "The local file doesn't look like a gameinfo.gi. Not touching it."

# --- download and check ------------------------------------------------------
DL="$(mktemp)"
NEW=""
cleanup() { rm -f "$DL"; [ -z "$NEW" ] || rm -f "$NEW"; }
trap cleanup EXIT

say "Downloading your config..."
curl -fsSL "$URL" -o "$DL" || die "Download failed. Check your connection, and that the repo is public."

grep -qF "$MARKER" "$DL" || die "Downloaded file is missing the marker line. Not replacing."
grep -qi "$SIGNATURE" "$DL" || die "Downloaded file doesn't look like a gameinfo.gi. Not replacing."

if cmp -s "$DL" "$TARGET"; then
    say "Already up to date. Nothing to do."
    exit 0
fi

# --- backup ------------------------------------------------------------------
DIR="$(dirname "$TARGET")"
BACKUP_DIR="$DIR/config-backup"
mkdir -p "$BACKUP_DIR"
BASE="$BACKUP_DIR/$(date +%Y-%m-%d)-BACKUP-GAMEINFO-GI"
BACKUP="$BASE.txt"
n=2
while [ -e "$BACKUP" ]; do
    BACKUP="$BASE-$n.txt"
    n=$((n + 1))
done
cp -p "$TARGET" "$BACKUP"
say "Backup saved: $BACKUP"

# --- swap and verify ---------------------------------------------------------
NEW="$(mktemp "$DIR/.gameinfo.XXXXXX")"
cp "$DL" "$NEW"
chmod "$(stat -c %a "$TARGET" 2>/dev/null || echo 644)" "$NEW"
mv "$NEW" "$TARGET"
NEW=""

if cmp -s "$DL" "$TARGET"; then
    say "Updated and verified. Restart Deadlock for it to take effect."
else
    cp -p "$BACKUP" "$TARGET"
    die "Verification failed. Your original file was restored from the backup."
fi
