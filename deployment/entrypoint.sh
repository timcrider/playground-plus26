#!/bin/bash
##########################################################################
#
# deployment/entrypoint.sh
# Docker entrypoint for Playground Plus
#
# 1. Initializes empty mounts with defaults (first-run)
# 2. Ensures all runtime directories exist
# 3. Runs prechecks (blocks on failure)
# 4. Starts angel in foreground as PID 1
#
##########################################################################

set -e

DEFAULTS_DIR="/app/defaults"

echo "Playground Plus — Container Startup"
echo ""

# ---------------------------------------------------------------
# Phase 1: First-run initialization
# Copy defaults into empty mount points
# ---------------------------------------------------------------

# soft/ — required config files
if [ -z "$(ls -A /app/soft/ 2>/dev/null)" ]; then
    echo "Initializing soft/ from defaults..."
    cp -a "$DEFAULTS_DIR/soft/"* /app/soft/
fi

# files/ — message templates, rooms, etc.
if [ -z "$(ls -A /app/files/ 2>/dev/null)" ]; then
    echo "Initializing files/ from defaults..."
    cp -a "$DEFAULTS_DIR/files/"* /app/files/
fi

# doc/ and help_files/ — documentation
if [ -z "$(ls -A /app/doc/ 2>/dev/null)" ]; then
    cp -a "$DEFAULTS_DIR/doc/"* /app/doc/ 2>/dev/null || true
fi
if [ -z "$(ls -A /app/help_files/ 2>/dev/null)" ]; then
    cp -a "$DEFAULTS_DIR/help_files/"* /app/help_files/ 2>/dev/null || true
fi

# ---------------------------------------------------------------
# Phase 1b: Apply PORT override from environment
# ---------------------------------------------------------------

if [ -n "$PORT" ] && [ -f /app/soft/config.msg ]; then
    sed -i "s/^port:.*/port:\t$PORT/" /app/soft/config.msg
    echo "Set talker port to $PORT from environment"
fi

# ---------------------------------------------------------------
# Phase 2: Ensure all runtime subdirectories exist
# ---------------------------------------------------------------

mkdir -p \
    /app/junk/rebooting \
    /app/logs \
    /app/backup \
    /app/files/players \
    /app/files/rooms \
    /app/files/notes \
    /app/files/items \
    /app/files/news \
    /app/files/socials \
    /app/files/whois \
    /app/files/defrag

# ---------------------------------------------------------------
# Phase 3: Run prechecks — abort on fatal errors
# ---------------------------------------------------------------

echo ""
if ! /app/deployment/precheck.sh; then
    echo ""
    echo "Prechecks failed. Server will not start."
    echo "Fix the errors above and restart the container."
    exit 1
fi

# ---------------------------------------------------------------
# Phase 4: Clean stale PID/socket files from previous runs
# ---------------------------------------------------------------

rm -f /app/junk/ANGEL_PID /app/junk/PID /app/junk/alive_socket /app/junk/intercom_socket

# ---------------------------------------------------------------
# Phase 5: Start angel as PID 1
# Forward signals for graceful shutdown
# ---------------------------------------------------------------

echo ""
echo "Starting Playground Plus server..."
echo ""

# Angel runs in foreground — it forks and monitors the talker process.
# Trap SIGTERM and SIGHUP to forward to angel for graceful shutdown.
_term() {
    echo "Received shutdown signal, stopping..."
    kill -TERM "$ANGEL_PID" 2>/dev/null
    wait "$ANGEL_PID"
}

trap _term SIGTERM SIGHUP SIGINT

cd /app
bin/angel &
ANGEL_PID=$!

# Wait for angel to finish (keeps container alive)
wait "$ANGEL_PID"
EXIT_CODE=$?

echo "Angel exited with code $EXIT_CODE"
exit $EXIT_CODE
