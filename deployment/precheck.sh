#!/bin/bash
##########################################################################
#
# deployment/precheck.sh
# Pre-startup validation for Playground Plus
#
# Checks configuration, files, directories, and port before allowing
# the server to start. Exits non-zero on fatal errors.
#
# Exit codes:
#   0 = all checks passed
#   1 = fatal error (server cannot start)
#
##########################################################################

set -e

ERRORS=0
WARNINGS=0

RED='\033[0;31m'
YELLOW='\033[0;33m'
GREEN='\033[0;32m'
NC='\033[0m'

fail() {
    echo -e "${RED}[FAIL]${NC} $1"
    ERRORS=$((ERRORS + 1))
}

warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
    WARNINGS=$((WARNINGS + 1))
}

pass() {
    echo -e "${GREEN}[ OK ]${NC} $1"
}

echo "============================================="
echo "  Playground Plus — Pre-startup Checks"
echo "============================================="
echo ""

# ---------------------------------------------------------------
# 1. Required soft/ message files (server exits with code 2 without these)
# ---------------------------------------------------------------
echo "--- Required configuration files ---"

REQUIRED_SOFT="config.msg frogs.msg admin.msg shutdowns.msg plists.msg pdefaults.msg session.msg deflog.msg rooms.msg"

for f in $REQUIRED_SOFT; do
    if [ -f "soft/$f" ]; then
        pass "soft/$f"
    else
        fail "soft/$f is missing (server will refuse to start)"
    fi
done

echo ""

# ---------------------------------------------------------------
# 2. Directory writability
# ---------------------------------------------------------------
echo "--- Directory writability ---"

for dir in junk logs files backup; do
    if [ -d "$dir" ]; then
        if touch "$dir/.precheck_test" 2>/dev/null; then
            rm -f "$dir/.precheck_test"
            pass "$dir/ is writable"
        else
            fail "$dir/ exists but is not writable"
        fi
    else
        fail "$dir/ directory does not exist"
    fi
done

echo ""

# ---------------------------------------------------------------
# 3. Port validation
# ---------------------------------------------------------------
echo "--- Port configuration ---"

if [ -f "soft/config.msg" ]; then
    PORT=$(grep "^port:" soft/config.msg | head -1 | awk -F'\t' '{print $NF}' | tr -d '[:space:]')

    if [ -z "$PORT" ]; then
        fail "No port configured in soft/config.msg"
    elif ! echo "$PORT" | grep -qE '^[0-9]+$'; then
        fail "Port value '$PORT' is not a number"
    elif [ "$PORT" -lt 1024 ] || [ "$PORT" -gt 65535 ]; then
        fail "Port $PORT is out of valid range (1024-65535)"
    else
        pass "Port $PORT is configured"

        # Check if port is already in use (best-effort, may not have ss/netstat)
        if command -v ss >/dev/null 2>&1; then
            if ss -tlnH 2>/dev/null | grep -qE ":${PORT}\b"; then
                fail "Port $PORT is already in use"
            else
                pass "Port $PORT is available"
            fi
        fi

        # Also check intercom port (port+1)
        ICOM_PORT=$((PORT + 1))
        if command -v ss >/dev/null 2>&1; then
            if ss -tlnH 2>/dev/null | grep -qE ":${ICOM_PORT}\b"; then
                warn "Intercom port $ICOM_PORT (port+1) is already in use"
            fi
        fi
    fi
fi

echo ""

# ---------------------------------------------------------------
# 4. Configuration sanity
# ---------------------------------------------------------------
echo "--- Configuration sanity ---"

if [ -f "soft/config.msg" ]; then
    # Check hc_passwd
    HC_PASSWD=$(grep "^hc_passwd:" soft/config.msg | head -1 | awk -F'\t' '{print $NF}' | tr -d '[:space:]')
    if [ "$HC_PASSWD" = "silly+rabbit" ]; then
        warn "hc_passwd is still the default 'silly+rabbit' — change this before exposing to a network"
    elif [ -z "$HC_PASSWD" ]; then
        fail "hc_passwd is empty in soft/config.msg"
    else
        pass "hc_passwd has been customized"
    fi

    # Check hcadmins
    HCADMINS=$(grep "^hcadmins:" soft/config.msg | head -1 | sed 's/^hcadmins:\t*//')
    if [ -z "$(echo "$HCADMINS" | tr -d '[:space:]')" ]; then
        warn "hcadmins is empty — no hardcoded admin accounts defined"
    else
        pass "hcadmins: $HCADMINS"
    fi

    # Check talker_name
    TALKER_NAME=$(grep "^talker_name:" soft/config.msg | head -1 | sed 's/^talker_name:\t*//')
    if [ -z "$(echo "$TALKER_NAME" | tr -d '[:space:]')" ]; then
        warn "talker_name is empty"
    else
        pass "talker_name: $TALKER_NAME"
    fi

    # Check talker_email
    TALKER_EMAIL=$(grep "^talker_email:" soft/config.msg | head -1 | sed 's/^talker_email:\t*//')
    if [ -z "$(echo "$TALKER_EMAIL" | tr -d '[:space:]')" ]; then
        warn "talker_email is empty"
    else
        pass "talker_email: $TALKER_EMAIL"
    fi
fi

echo ""

# ---------------------------------------------------------------
# 5. Room and message files (non-fatal)
# ---------------------------------------------------------------
echo "--- Room and message files ---"

for f in main.rooms system.rooms; do
    if [ -f "files/$f" ]; then
        pass "files/$f"
    else
        warn "files/$f is missing (rooms may not initialize properly)"
    fi
done

for f in connect.msg motd.msg version.msg disclaimer.msg; do
    if [ -f "files/$f" ]; then
        pass "files/$f"
    else
        warn "files/$f is missing (non-fatal, but users may see blank screens)"
    fi
done

echo ""

# ---------------------------------------------------------------
# Summary
# ---------------------------------------------------------------
echo "============================================="
if [ "$ERRORS" -gt 0 ]; then
    echo -e "${RED}  FAILED: $ERRORS error(s), $WARNINGS warning(s)${NC}"
    echo -e "${RED}  Server startup blocked.${NC}"
    echo "============================================="
    exit 1
elif [ "$WARNINGS" -gt 0 ]; then
    echo -e "${YELLOW}  PASSED with $WARNINGS warning(s)${NC}"
    echo "============================================="
    exit 0
else
    echo -e "${GREEN}  All checks passed.${NC}"
    echo "============================================="
    exit 0
fi
