# Minecraft Server Helper Scripts

This repository contains Bash scripts to keep a Minecraft Java server updated, backed up, and restartable after VPS reboots.

## Files

- `update.sh`: checks Mojang metadata, downloads a newer server jar when available, gracefully stops the server, runs a world backup, updates the jar, and starts the server.
- `backup_world.sh`: creates a compressed backup of the `world` directory.
- `start_server.sh`: starts the server in a detached `screen` session and avoids duplicate starts if the session already exists.

## Requirements

Install these commands on your server:

- `bash`
- `curl`
- `jq`
- `screen`
- `java` (Java 25+ by default)
- `tar`
- `shasum` or `sha1sum`

## Directory Layout

Scripts support two layouts:

1. Scripts in server root:

```text
/server/
  minecraft_server.jar
  world/
  update.sh
  backup_world.sh
  start_server.sh
```

2. Scripts in helper subfolder:

```text
/server/
  minecraft_server.jar
  world/
  mc-auto-updater/
    update.sh
    backup_world.sh
    start_server.sh
```

## Script Configuration

### `update.sh` defaults

- `UPDATE_TO_SNAPSHOT=false`
- `BACKUP_DIR=world_backups`
- `LOG_FILENAME=auto_updater.log`
- `RAM_INITIAL=512m`
- `RAM_MAX=3g`
- `JAVA_CMD=java`
- `JAVA_REQUIRED_MAJOR=25`
- `SCREEN_NAME=minecraft`

Edit values directly in `update.sh`, or export environment variables before running where supported.

### `backup_world.sh` environment variables

- `BACKUP_DIR` (default `world_backups`)
- `LOG_FILENAME` (default `auto_updater.log`)

Usage:

```bash
./backup_world.sh [current_server_jar_sha1]
```

### `start_server.sh` environment variables

- `RAM_INITIAL` (default `512m`)
- `RAM_MAX` (default `3g`)
- `JAVA_CMD` (default `java`)
- `JAVA_REQUIRED_MAJOR` (default `25`)
- `SCREEN_NAME` (default `minecraft`)
- `LOG_FILENAME` (default `auto_updater.log`)

Usage:

```bash
./start_server.sh
```

## First-Time Setup

From the script directory:

```bash
chmod +x update.sh backup_world.sh start_server.sh
```

Run a manual start:

```bash
./start_server.sh
```

Run a manual update check:

```bash
./update.sh
```

## Automation

### 1. Auto-start on reboot

Open crontab:

```bash
crontab -e
```

Add:

```cron
@reboot /absolute/path/to/start_server.sh
```

### 2. Periodic update checks

Example: every 30 minutes:

```cron
*/30 * * * * /absolute/path/to/update.sh
```

## Logs and Backups

- Log file: `<script_dir>/auto_updater.log` (or custom `LOG_FILENAME`)
- Backup location: `<script_dir>/world_backups/` (or custom `BACKUP_DIR`)

Backups are named like:

```text
world_backup_YYYY-MM-DDTHH-MM-SS_sha=<sha1>.tar.gz
```

## Useful `screen` Commands

List sessions:

```bash
screen -list
```

Attach to Minecraft console:

```bash
screen -r minecraft
```

Detach from screen (keep server running):

- Press `Ctrl+A`, then `D`

## Notes

- `start_server.sh` skips starting if the configured `screen` session already exists.
- `update.sh` only updates when upstream jar SHA1 differs from local jar SHA1.
- If Java is too old, scripts exit with an error and log the reason.
