#!/bin/sh
#
# firmware_update.sh — Trigger OTA firmware update from the gateway itself
#
# Sends MSG_CMD_FIRMWARE_UPGRADE (cmd=24) to the local gateway TCP socket.
# The gateway uses /root/fw_local/<model>/ if present, otherwise downloads from S3.
#
# Usage:
#   firmware_update.sh <device_id> [port]
#
# Arguments:
#   device_id   Device ID in decimal (1234) or hex (0x4D2)
#   port        (optional) TCP port — auto-scanned 6060-6070 if omitted
#
# Examples:
#   firmware_update.sh 1234
#   firmware_update.sh 0x4D2
#   firmware_update.sh 0x9B0B 6061

PORT_MIN=6060
PORT_MAX=6070
LOCALHOST="127.0.0.1"

usage() {
    echo "Usage: $0 <device_id> [port]"
    echo ""
    echo "  device_id  decimal (1234) or hex (0x4D2)"
    echo "  port       optional, auto-scanned ${PORT_MIN}-${PORT_MAX} if omitted"
    exit 1
}

# Parse device_id — handles both decimal and 0x hex via shell arithmetic
parse_device_id() {
    local val="$1"
    local result

    # Strip surrounding whitespace
    val=$(echo "$val" | tr -d ' ')

    # Convert hex string manually if needed (ash handles 0x in $(()))
    result=$(( val )) 2>/dev/null
    if [ $? -ne 0 ] || [ -z "$result" ]; then
        echo "[ERROR] Invalid device_id '$1'" >&2
        echo "        Use decimal (1234) or hex (0x4D2)" >&2
        exit 1
    fi
    echo "$result"
}

# Check if a port is open on localhost
# Returns 0 if open, non-zero if refused/unavailable
port_open() {
    local port="$1"
    nc -w 1 "$LOCALHOST" "$port" </dev/null 2>/dev/null
    return $?
}

# Scan PORT_MIN to PORT_MAX, echo first open port or -1
find_port() {
    local port="$PORT_MIN"
    while [ "$port" -le "$PORT_MAX" ]; do
        if port_open "$port"; then
            echo "$port"
            return 0
        fi
        port=$(( port + 1 ))
    done
    echo "-1"
}

# ---- argument validation ----

if [ $# -lt 1 ] || [ $# -gt 2 ]; then
    usage
fi

DEVICE_ID=$(parse_device_id "$1")
PORT=0

if [ $# -eq 2 ]; then
    PORT="$2"
fi

# ---- port resolution ----

if [ "$PORT" -eq 0 ]; then
    printf "Scanning ports %d-%d on %s ...\n" "$PORT_MIN" "$PORT_MAX" "$LOCALHOST"
    PORT=$(find_port)
    if [ "$PORT" = "-1" ]; then
        echo "[ERROR] No gateway service found on ${LOCALHOST} ports ${PORT_MIN}-${PORT_MAX}"
        echo "        Check that the gateway process is running"
        exit 1
    fi
    echo "Found open port: $PORT"
fi

# ---- build message ----

HEX_ID=$(printf '%X' "$DEVICE_ID")
MSG=$(printf '#[{"type":1,"cmd":24,"payload":{"device_id":%d}}]#' "$DEVICE_ID")

echo ""
echo "Host     : ${LOCALHOST}:${PORT}"
echo "Device ID: ${DEVICE_ID} (0x${HEX_ID})"
echo "Message  : ${MSG}"
echo ""

# ---- send and receive ----

RESPONSE=$(printf '%s' "$MSG" | nc -w 3 "$LOCALHOST" "$PORT" 2>/dev/null)
NC_EXIT=$?

if [ "$NC_EXIT" -ne 0 ]; then
    echo "[ERROR] Failed to connect to ${LOCALHOST}:${PORT}"
    echo "        Is the gateway service running?"
    exit 1
fi

echo "[OK]  Connected and command sent"

if [ -n "$RESPONSE" ]; then
    echo "[>>]  Gateway response: $RESPONSE"
else
    echo "[OK]  No response (normal for firmware upgrade command)"
fi

echo ""
echo "Update triggered. Monitor progress with:"
echo "  logread -f | grep -i update"
