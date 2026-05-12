#!/bin/bash

host=$1
file_name=$2
PASS_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/utility"
PASS_FILE="${GW_ROOT_PASS_FILE:-$PASS_DIR/gateway_root_pass}"

get_gateway_password() {
    if [ -n "$GW_ROOT_PASS" ]; then
        return
    fi

    if [ -f "$PASS_FILE" ]; then
        GW_ROOT_PASS="$(cat "$PASS_FILE")"
        return
    fi

    mkdir -p "$PASS_DIR"
    chmod 700 "$PASS_DIR"
    read -r -s -p "Gateway root password: " GW_ROOT_PASS
    echo

    if [ -z "$GW_ROOT_PASS" ]; then
        echo "Error: Empty gateway password."
        exit 1
    fi

    printf '%s' "$GW_ROOT_PASS" > "$PASS_FILE"
    chmod 600 "$PASS_FILE"
    echo "Saved gateway password to $PASS_FILE"
}

echo "making ssh connection to ${host}"
get_gateway_password

if [ -n "$file_name" ]; then
    log_file="${file_name}_$(date +'%d-%m-%Y_%H-%M-%S').log"
    echo "Saving logs to: ${log_file}"
    SSHPASS="$GW_ROOT_PASS" sshpass -e ssh \
      -o StrictHostKeyChecking=no \
      -o HostKeyAlgorithms=+ssh-rsa \
      -o PubkeyAcceptedKeyTypes=+ssh-rsa \
      root@${host} "logread -f" | tee "${log_file}"
else
    SSHPASS="$GW_ROOT_PASS" sshpass -e ssh \
      -o StrictHostKeyChecking=no \
      -o HostKeyAlgorithms=+ssh-rsa \
      -o PubkeyAcceptedKeyTypes=+ssh-rsa \
      root@${host}
fi
