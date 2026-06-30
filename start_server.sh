#!/usr/bin/env bash
set -Eeuo pipefail

# Starts the Minecraft server in a detached screen session.
# Safe to call from cron @reboot or a systemd service.
# Example cron entry:
# @reboot /absolute/path/to/start_server.sh

RAM_INITIAL="${RAM_INITIAL:-512m}"
RAM_MAX="${RAM_MAX:-3g}"
JAVA_CMD="${JAVA_CMD:-java}"
JAVA_REQUIRED_MAJOR="${JAVA_REQUIRED_MAJOR:-25}"
SCREEN_NAME="${SCREEN_NAME:-minecraft}"
LOG_FILENAME="${LOG_FILENAME:-auto_updater.log}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ -f "$SCRIPT_DIR/minecraft_server.jar" || -d "$SCRIPT_DIR/world" ]]; then
  SERVER_DIR="$SCRIPT_DIR"
else
  SERVER_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
fi

LOG_FILE="$SCRIPT_DIR/$LOG_FILENAME"
JAR_PATH="$SERVER_DIR/minecraft_server.jar"

# Cron often has a minimal PATH.
export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:${PATH:-}"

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

get_java_major_version() {
  local version_line
  version_line="$($JAVA_CMD -version 2>&1 | head -n1)"
  printf '%s\n' "$version_line" | sed -E 's/.*version "([0-9]+)(\.[^"]*)?".*/\1/'
}

screen_session_exists() {
  screen -list 2>/dev/null | grep -Eq "[.]${SCREEN_NAME}[[:space:]]"
}

main() {
  require_cmd screen
  require_cmd "$JAVA_CMD"

  if [[ ! -f "$JAR_PATH" ]]; then
    die "Server jar not found at $JAR_PATH"
  fi

  local java_major
  java_major="$(get_java_major_version)"
  if [[ -z "$java_major" || ! "$java_major" =~ ^[0-9]+$ ]]; then
    die "Could not determine Java version from: $($JAVA_CMD -version 2>&1 | head -n1)"
  fi
  if (( java_major < JAVA_REQUIRED_MAJOR )); then
    die "Java ${JAVA_REQUIRED_MAJOR}+ is required, but this server is using Java ${java_major}."
  fi

  if screen_session_exists; then
    log "Screen session '$SCREEN_NAME' already running; skipping start."
    return 0
  fi

  (
    cd "$SERVER_DIR"
    screen -S "$SCREEN_NAME" -d -m "$JAVA_CMD" -Xms"$RAM_INITIAL" -Xmx"$RAM_MAX" -jar minecraft_server.jar nogui
  )

  log "Server started in screen session '$SCREEN_NAME'."
}

main "$@"
