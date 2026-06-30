#!/usr/bin/env bash
set -Eeuo pipefail

# Creates a compressed backup of the world directory.
# Usage: ./backup_world.sh [current_server_jar_sha1]

BACKUP_DIR="${BACKUP_DIR:-world_backups}"
LOG_FILENAME="${LOG_FILENAME:-auto_updater.log}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ -f "$SCRIPT_DIR/minecraft_server.jar" || -d "$SCRIPT_DIR/world" ]]; then
  SERVER_DIR="$SCRIPT_DIR"
else
  SERVER_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
fi

LOG_FILE="$SCRIPT_DIR/$LOG_FILENAME"
BACKUP_PATH="$SCRIPT_DIR/$BACKUP_DIR"
WORLD_PATH="$SERVER_DIR/world"

log() {
  local line
  line="$(date '+%Y-%m-%d %H:%M:%S') $*"
  printf '%s\n' "$line" | tee -a "$LOG_FILE"
}

main() {
  local current_sha timestamp backup_file
  current_sha="${1:-none}"

  mkdir -p "$BACKUP_PATH"

  if [[ ! -d "$WORLD_PATH" ]]; then
    log "World directory not found at $WORLD_PATH; skipping backup."
    return 0
  fi

  timestamp="$(date '+%Y-%m-%dT%H-%M-%S')"
  backup_file="$BACKUP_PATH/world_backup_${timestamp}_sha=${current_sha}.tar.gz"
  (
    cd "$SERVER_DIR"
    tar -czf "$backup_file" "world"
  )

  log "Backed up world to $backup_file"
}

main "$@"
