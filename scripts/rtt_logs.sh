#!/bin/bash
# Usage: rtt_logs.sh [<output_file_base>]
#
# Connects to J-Link RTT via JLinkGDBServer (no CPU halt — safe for BLE/SoftDevice).
# If output_file_base is provided, saves to <output_file_base>_DD-MM-YYYY_HH-MM-SS.log
# and also shows live on terminal.
# If no argument, only shows on terminal.

INTERFACE="SWD"
SPEED="4000"
GDB_PORT_BASE="2331"
RTT_PORT_BASE="19021"

# Find a free TCP port starting from base
find_free_port() {
    local port=$1
    while nc -z 127.0.0.1 "$port" 2>/dev/null; do
        port=$((port + 1))
    done
    echo "$port"
}

GDB_PORT=$(find_free_port "$GDB_PORT_BASE")
RTT_PORT=$(find_free_port "$RTT_PORT_BASE")

# --- Select target device ---
echo "Select target device:"
echo "  1. nRF52832_xxAA  [default]"
echo "  2. nRF52840_xxAA"
read -rp "Select [1/2] (Enter = 1): " dev_choice
case "$dev_choice" in
    2) DEVICE="nRF52840_xxAA" ;;
    *) DEVICE="nRF52832_xxAA" ;;
esac
echo "Device: ${DEVICE}"

# --- Find connected J-Link devices via USB sysfs ---
jlink_serials=()
jlink_names=()
for d in /sys/bus/usb/devices/*/; do
    vendor=$(cat "${d}idVendor" 2>/dev/null)
    if [ "$vendor" = "1366" ]; then
        serial=$(cat "${d}serial" 2>/dev/null)
        product=$(cat "${d}product" 2>/dev/null)
        if [ -n "$serial" ]; then
            jlink_serials+=("$serial")
            jlink_names+=("${product:-J-Link}")
        fi
    fi
done

if [ ${#jlink_serials[@]} -eq 0 ]; then
    echo "No J-Link devices found. Connect a JTAG and try again."
    exit 1
fi

# --- Select J-Link ---
if [ ${#jlink_serials[@]} -eq 1 ]; then
    selected_sn="${jlink_serials[0]}"
    echo "Found: ${jlink_names[0]} (SN: ${selected_sn})"
else
    echo "Multiple J-Link devices found:"
    for i in "${!jlink_serials[@]}"; do
        echo "  $((i+1)). ${jlink_names[$i]} — SN: ${jlink_serials[$i]}"
    done
    while true; do
        read -rp "Select device [1-${#jlink_serials[@]}]: " choice
        if [[ "$choice" =~ ^[0-9]+$ ]] && [ "$choice" -ge 1 ] && [ "$choice" -le "${#jlink_serials[@]}" ]; then
            selected_sn="${jlink_serials[$((choice-1))]}"
            echo "Selected: ${jlink_names[$((choice-1))]} (SN: ${selected_sn})"
            break
        fi
        echo "  Invalid selection, try again."
    done
fi

# --- Prepare output file if requested ---
FILE_BASE="$1"
SAVE_FILE=""
if [ -n "$FILE_BASE" ]; then
    TIMESTAMP=$(date +'%d-%m-%Y_%H-%M-%S')
    SAVE_FILE="${FILE_BASE}_${TIMESTAMP}.log"
    echo "Saving to : ${SAVE_FILE}"
fi

# --- Start JLinkGDBServer (connects without halting CPU — safe for BLE) ---
TMP_LOG=$(mktemp /tmp/rtt_gdb_XXXXXX.log)

echo "Connecting — Device: ${DEVICE}, Interface: ${INTERFACE}, Speed: ${SPEED}kHz ..."

# Strip leading zeros from serial number (J-Link expects plain integer)
sn_stripped=$(echo "$selected_sn" | sed 's/^0*//')

JLinkGDBServerCLExe \
    -Device        "$DEVICE" \
    -if            "$INTERFACE" \
    -Speed         "$SPEED" \
    -select        "usb=${sn_stripped}" \
    -port          "$GDB_PORT" \
    -RTTTelnetPort "$RTT_PORT" \
    -nogui \
    -nohalt \
    > "$TMP_LOG" 2>&1 &
GDB_PID=$!

cleanup() {
    kill "$GDB_PID" 2>/dev/null
    wait "$GDB_PID" 2>/dev/null
    rm -f "$TMP_LOG"
    echo
    echo "Stopped."
    [ -n "$SAVE_FILE" ] && echo "Log saved to: ${SAVE_FILE}"
    exit 0
}
trap cleanup INT TERM

# Wait for GDB server to connect and start RTT server
echo "Waiting for RTT server on port ${RTT_PORT}..."
for i in $(seq 1 10); do
    sleep 1
    if ! kill -0 "$GDB_PID" 2>/dev/null; then
        echo "Error: JLinkGDBServer failed to start."
        cat "$TMP_LOG"
        rm -f "$TMP_LOG"
        exit 1
    fi
    if nc -z 127.0.0.1 "$RTT_PORT" 2>/dev/null; then
        echo "RTT server ready."
        break
    fi
    if [ "$i" -eq 10 ]; then
        echo "Error: RTT server did not start on port ${RTT_PORT}."
        echo "GDB server output:"
        cat "$TMP_LOG"
        kill "$GDB_PID" 2>/dev/null
        rm -f "$TMP_LOG"
        exit 1
    fi
done

echo "--- Live RTT log (Ctrl+C to stop) ---"

# --- Python timestamper: [DD-MM-YYYY HH:MM:SS:MSS] <line> ---
STAMP_PY='
import sys, datetime
for line in sys.stdin:
    line = line.rstrip("\r\n")
    if not line:
        continue
    now = datetime.datetime.now()
    ts = now.strftime("[%d-%m-%Y %H:%M:%S:") + "{:03d}]".format(now.microsecond // 1000)
    sys.stdout.write(ts + " " + line + "\n")
    sys.stdout.flush()
'

if [ -n "$SAVE_FILE" ]; then
    nc 127.0.0.1 "$RTT_PORT" | python3 -u -c "$STAMP_PY" | tee "$SAVE_FILE"
else
    nc 127.0.0.1 "$RTT_PORT" | python3 -u -c "$STAMP_PY"
fi

cleanup
