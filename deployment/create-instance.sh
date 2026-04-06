#!/bin/bash
##########################################################################
#
# deployment/create-instance.sh
# Scaffold a new pgplus instance for deployment
#
# Usage:
#   ./create-instance.sh <name> [port]
#
# Creates deployment/instance/<name>/ with config and data directories,
# sets the port and talker name, and generates an .env file.
#
##########################################################################

set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

usage() {
    echo "Usage: $0 <name> [port]"
    echo ""
    echo "  name   Instance name (alphanumeric and hyphens, e.g., 'mytalker')"
    echo "  port   Port number (default: 7777, range: 1024-65535)"
    echo ""
    echo "Creates: deployment/instance/<name>/"
    exit 1
}

# Validate arguments
NAME="$1"
PORT="${2:-7777}"

if [ -z "$NAME" ]; then
    usage
fi

# Validate name (alphanumeric and hyphens only)
if ! echo "$NAME" | grep -qE '^[a-zA-Z0-9]([a-zA-Z0-9-]*[a-zA-Z0-9])?$'; then
    echo "Error: Instance name must be alphanumeric (hyphens allowed, not at start/end)"
    exit 1
fi

# Validate port
if ! echo "$PORT" | grep -qE '^[0-9]+$'; then
    echo "Error: Port must be a number"
    exit 1
fi
if [ "$PORT" -lt 1024 ] || [ "$PORT" -gt 65535 ]; then
    echo "Error: Port must be between 1024 and 65535"
    exit 1
fi

INSTANCE_DIR="$SCRIPT_DIR/instance/$NAME"

if [ -d "$INSTANCE_DIR" ]; then
    echo "Error: Instance '$NAME' already exists at $INSTANCE_DIR"
    exit 1
fi

echo "Creating instance '$NAME' on port $PORT..."
echo ""

# Create directory structure
mkdir -p \
    "$INSTANCE_DIR/soft" \
    "$INSTANCE_DIR/files/players" \
    "$INSTANCE_DIR/files/rooms" \
    "$INSTANCE_DIR/files/notes" \
    "$INSTANCE_DIR/files/items" \
    "$INSTANCE_DIR/files/news" \
    "$INSTANCE_DIR/files/socials" \
    "$INSTANCE_DIR/files/whois" \
    "$INSTANCE_DIR/files/defrag" \
    "$INSTANCE_DIR/logs" \
    "$INSTANCE_DIR/backup"

# Copy default soft/ config
cp "$REPO_DIR/soft/"*.msg "$INSTANCE_DIR/soft/"

# Copy default files/ (messages, rooms, data files)
for f in "$REPO_DIR/files/"*.msg "$REPO_DIR/files/"*.rooms; do
    [ -f "$f" ] && cp "$f" "$INSTANCE_DIR/files/"
done

# Copy other default data files
for f in banish describe pluralthings robots sfx things; do
    [ -f "$REPO_DIR/files/$f" ] && cp "$REPO_DIR/files/$f" "$INSTANCE_DIR/files/"
done

# Set port in config.msg
sed -i "s/^port:	.*/port:	$PORT/" "$INSTANCE_DIR/soft/config.msg"

# Set talker name (capitalize first letter of instance name)
DISPLAY_NAME="$(echo "$NAME" | sed 's/-/ /g' | sed 's/\b\(.\)/\u\1/g')"
sed -i "s/^talker_name:	.*/talker_name:	$DISPLAY_NAME/" "$INSTANCE_DIR/soft/config.msg"

# Create .env file for docker compose
# Detect host project dir for Docker-outside-of-Docker volume mounts
HOST_PROJECT_DIR=""
CONTAINER_ID="$(hostname)"
if docker inspect "$CONTAINER_ID" >/dev/null 2>&1; then
    HOST_PROJECT_DIR="$(docker inspect "$CONTAINER_ID" --format '{{range .Mounts}}{{if eq .Destination "'"$REPO_DIR"'"}}{{.Source}}{{end}}{{end}}')"
fi

cat > "$INSTANCE_DIR/.env" << EOF
INSTANCE_NAME=$NAME
PORT=$PORT
HOST_PROJECT_DIR=${HOST_PROJECT_DIR:-$REPO_DIR}
EOF

echo "Instance created at: $INSTANCE_DIR"
echo ""
echo "Directory structure:"
echo "  $INSTANCE_DIR/"
echo "  ├── soft/          (configuration — edit config.msg)"
echo "  ├── files/         (messages, rooms, player data)"
echo "  ├── logs/          (server logs)"
echo "  └── backup/        (daily backups)"
echo ""
echo "Configuration:"
echo "  Port:        $PORT"
echo "  Talker name: $DISPLAY_NAME"
echo "  Config:      $INSTANCE_DIR/soft/config.msg"
echo ""
echo "To start:"
echo "  cd $SCRIPT_DIR"
echo "  docker compose --profile instance --env-file instance/$NAME/.env up --build"
echo ""
echo "To run multiple instances simultaneously, use a project name:"
echo "  docker compose --profile instance --env-file instance/$NAME/.env -p pgplus-$NAME up --build"
