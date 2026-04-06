# Playground Plus — Docker Deployment

## Quick Start

### Dev Mode (repo as mounts)

Uses the repository's own `soft/`, `files/`, `logs/`, and `backup/` directories:

```bash
cd deployment
docker compose --profile dev up --build
```

Connect: `telnet localhost 7777`

### Instance Mode (isolated deployment)

Create a named instance with its own config and data:

```bash
cd deployment
chmod +x create-instance.sh
./create-instance.sh mytalker 8888
```

Edit `instance/mytalker/soft/config.msg` to customize, then:

```bash
docker compose --profile instance --env-file instance/mytalker/.env up --build
```

Connect: `telnet localhost 8888`

## Multiple Instances

Each instance gets its own port, data, and container:

```bash
./create-instance.sh talker1 7777
./create-instance.sh talker2 8888
./create-instance.sh talker3 9999

# Start each with a unique project name
docker compose --profile instance --env-file instance/talker1/.env -p pgplus-talker1 up -d --build
docker compose --profile instance --env-file instance/talker2/.env -p pgplus-talker2 up -d --build
docker compose --profile instance --env-file instance/talker3/.env -p pgplus-talker3 up -d --build
```

## Directory Layout

### Instance structure

```
deployment/
├── Dockerfile
├── docker-compose.yml
├── create-instance.sh
├── build.sh              # Non-interactive build (used by Dockerfile)
├── entrypoint.sh         # Container startup orchestrator
├── precheck.sh           # Pre-startup validation
└── instance/
    └── mytalker/
        ├── .env          # INSTANCE_NAME=mytalker, PORT=8888
        ├── soft/         # Configuration (config.msg, etc.)
        ├── files/        # Messages, rooms, player data
        ├── logs/         # Server logs
        └── backup/       # Daily backups
```

### What gets mounted

| Directory | Purpose | Persisted |
|-----------|---------|-----------|
| `soft/` | Server configuration (config.msg and message templates) | Yes |
| `files/` | Player data, rooms, messages, news, notes | Yes |
| `logs/` | Server logs (boot, error, connection, etc.) | Yes |
| `backup/` | Daily backups | Yes |
| `junk/` | PID files, unix sockets (ephemeral) | No |

## Pre-startup Checks

The entrypoint runs validation before starting the server:

- **Required files**: All 9 `soft/*.msg` files must exist
- **Directory writability**: `junk/`, `logs/`, `files/`, `backup/` must be writable
- **Port validation**: Port must be in range 1024–65535 and not already bound
- **Config sanity**: Warns if `hc_passwd` is still the default, if `hcadmins` is empty, etc.

If any fatal check fails, the container logs the errors and exits without starting the server.

## Configuration

Edit `soft/config.msg` in your instance (or repo for dev mode):

| Key | Description | Default |
|-----|-------------|---------|
| `port` | Server port (1024–65535) | 7777 |
| `talker_name` | Display name | Playground Plus |
| `hcadmins` | Space-separated admin usernames | coder sysop admin |
| `hc_passwd` | Admin login password | silly+rabbit |
| `talker_email` | Contact email | pgplus@ewtoo.org |
| `backup_hour` | Daily backup hour (24h, -1 = off) | 3 |

See `soft/config.msg` for the full list of options.

## Stopping

```bash
# Dev mode
docker compose --profile dev down

# Instance mode
docker compose --profile instance --env-file instance/mytalker/.env down

# Named project
docker compose -p pgplus-talker1 down
```

## Rebuilding

After source code changes:

```bash
docker compose --profile dev up --build
```

The `--build` flag triggers a fresh multi-stage build.

## Troubleshooting

**Container exits immediately**: Check the logs with `docker compose --profile dev logs`. Precheck failures are printed with `[FAIL]` markers explaining what's wrong.

**"Port already in use"**: Another process or container is using that port. Change the port in `soft/config.msg` or stop the conflicting service.

**Empty talker (no rooms)**: Ensure `files/main.rooms` and `files/system.rooms` exist. For instances, the `create-instance.sh` script copies these automatically.

**Player data missing after restart**: Ensure you're using the correct `--env-file` so volumes mount to the right instance directory.
