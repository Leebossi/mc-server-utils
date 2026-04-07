#!/usr/bin/env bash
set -Eeuo pipefail

# Cron-friendly Minecraft server auto-updater.
# Requirements: curl, jq, screen, java, tar, and either shasum or sha1sum.
# Works whether this script is placed directly in the server folder
# or inside a helper subfolder such as `mc-auto-updater/`.
# Example cron entry (every 30 minutes):
# */30 * * * * /path/to/update.sh

UPDATE_TO_SNAPSHOT=false
BACKUP_DIR="world_backups"
LOG_FILENAME="auto_updater.log"
RAM_INITIAL="512m"
RAM_MAX="3g"
JAVA_CMD="${JAVA_CMD:-java}"
JAVA_REQUIRED_MAJOR="25"
MANIFEST_URL="https://launchermeta.mojang.com/mc/game/version_manifest.json"
SCREEN_NAME="minecraft"

# Cron often has a minimal PATH.
export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:${PATH:-}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ -f "$SCRIPT_DIR/minecraft_server.jar" || -d "$SCRIPT_DIR/world" ]]; then
  SERVER_DIR="$SCRIPT_DIR"
else
  SERVER_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
fi
LOG_FILE="$SCRIPT_DIR/$LOG_FILENAME"
BACKUP_PATH="$SCRIPT_DIR/$BACKUP_DIR"
JAR_PATH="$SERVER_DIR/minecraft_server.jar"
WORLD_PATH="$SERVER_DIR/world"
TMP_JAR="$SCRIPT_DIR/.minecraft_server.jar.download"

log() {
  local line
  line="$(date '+%Y-%m-%d %H:%M:%S') $*"
  printf '%s\n' "$line" | tee -a "$LOG_FILE"
}

die() {
  log "ERROR: $*"
  exit 1
}

require_cmd() {
  if ! command -v "$1" >/dev/null 2>&1; then
    die "Missing required command: $1"
  fi
}

sha1_file() {
  if command -v shasum >/dev/null 2>&1; then
    shasum -a 1 "$1" | awk '{print $1}'
  elif command -v sha1sum >/dev/null 2>&1; then
    sha1sum "$1" | awk '{print $1}'
  else
    log "Missing SHA1 utility (shasum or sha1sum)."
    exit 1
  fi
}

screen_stuff() {
  local message="$1"
  screen -S "$SCREEN_NAME" -X stuff "$message$(printf '\r')" >/dev/null 2>&1 || true
}

get_java_major_version() {
  local version_line
  version_line="$($JAVA_CMD -version 2>&1 | head -n1)"
  printf '%s\n' "$version_line" | sed -E 's/.*version "([0-9]+)(\.[^"]*)?".*/\1/'
}

cleanup() {
  rm -f "$TMP_JAR"
}

on_error() {
  local exit_code=$?
  log "ERROR: command failed on line ${1}: ${BASH_COMMAND} (exit ${exit_code})"
  exit "$exit_code"
}

trap cleanup EXIT
trap 'on_error ${LINENO}' ERR

main() {
  require_cmd curl
  require_cmd jq
  require_cmd screen
  require_cmd tar
  require_cmd "$JAVA_CMD"

  cd "$SCRIPT_DIR"

  log "Starting updater"
  log "Script directory: $SCRIPT_DIR"
  log "Server directory: $SERVER_DIR"

  java_major="$(get_java_major_version)"
  log "Using Java command: $JAVA_CMD"
  log "Detected Java major version: $java_major"
  if [[ -z "$java_major" || ! "$java_major" =~ ^[0-9]+$ ]]; then
    die "Could not determine Java version from: $($JAVA_CMD -version 2>&1 | head -n1)"
  fi
  if (( java_major < JAVA_REQUIRED_MAJOR )); then
    die "Java ${JAVA_REQUIRED_MAJOR}+ is required, but this server is using Java ${java_major}. Set JAVA_CMD to a newer Java binary or upgrade Java."
  fi

  manifest_json="$(curl -fsSL "$MANIFEST_URL")"

  if [[ "$UPDATE_TO_SNAPSHOT" == true ]]; then
    minecraft_ver="$(printf '%s' "$manifest_json" | jq -r '.latest.snapshot')"
  else
    minecraft_ver="$(printf '%s' "$manifest_json" | jq -r '.latest.release')"
  fi

  if [[ -f "$JAR_PATH" ]]; then
    cur_ver="$(sha1_file "$JAR_PATH")"
  else
    cur_ver=""
    log "No existing server jar found at $JAR_PATH; a fresh jar will be downloaded."
  fi

  version_url="$(printf '%s' "$manifest_json" | jq -r --arg ver "$minecraft_ver" '.versions[] | select(.id == $ver) | .url' | head -n1)"
  if [[ -z "$version_url" || "$version_url" == "null" ]]; then
    log "Could not resolve metadata URL for version $minecraft_ver"
    exit 1
  fi

  jar_data="$(curl -fsSL "$version_url")"
  jar_sha="$(printf '%s' "$jar_data" | jq -r '.downloads.server.sha1')"
  jar_url="$(printf '%s' "$jar_data" | jq -r '.downloads.server.url')"

  log "Your sha1 is ${cur_ver:-<none>}. Latest version is ${minecraft_ver} with sha1 of ${jar_sha}"

  if [[ "$cur_ver" == "$jar_sha" ]]; then
    log "Server is already up to date."
    exit 0
  fi

  log "Updating server..."
  log "Downloading .jar from $jar_url..."
  curl -fsSL "$jar_url" -o "$TMP_JAR"
  log "Downloaded."

  screen_stuff "say ATTENTION: Server will shutdown temporarily to update in 30 seconds."
  log "Shutting down server in 30 seconds."

  for i in 20 10; do
    sleep 10
    screen_stuff "say Shutdown in ${i} seconds"
  done

  for ((i=9; i>=1; i--)); do
    sleep 1
    screen_stuff "say Shutdown in ${i} seconds"
  done
  sleep 1

  log "Stopping server."
  screen_stuff "stop"
  sleep 5

  log "Backing up world..."
  mkdir -p "$BACKUP_PATH"

  if [[ -d "$WORLD_PATH" ]]; then
    timestamp="$(date '+%Y-%m-%dT%H-%M-%S')"
    backup_file="$BACKUP_PATH/world_backup_${timestamp}_sha=${cur_ver:-none}.tar.gz"
    (
      cd "$SERVER_DIR"
      tar -czf "$backup_file" "world"
    )
    log "Backed up world to $backup_file"
  else
    log "World directory not found at $WORLD_PATH; skipping backup."
  fi

  log "Updating server .jar"
  if [[ "$TMP_JAR" == "$JAR_PATH" ]]; then
    die "Temporary download path matches the live server jar path."
  fi
  mv -f "$TMP_JAR" "$JAR_PATH"

  log "Starting server..."
  (
    cd "$SERVER_DIR"
    screen -S "$SCREEN_NAME" -d -m "$JAVA_CMD" -Xms"$RAM_INITIAL" -Xmx"$RAM_MAX" -jar minecraft_server.jar nogui
  )

  log "Update completed successfully."
}

main "$@"
