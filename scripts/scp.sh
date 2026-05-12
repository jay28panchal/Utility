#!/bin/bash

host=$1
filename=$2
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

extension="${filename##*.}"

if [ "$filename" == "spi_listener" ] || [ "$filename" == "exec_schedule" ] || [ "$extension" == "sh" ] ; then
    destination="/usr/bin"
    require_postscrpt=0
    if [ "$extension" == "sh" ] ; then
        require_prescrpt=0
    else
        make
        if [ "$extension" == "spi_listener" ] ; then
            require_prescrpt=1
            pre_script="/usr/bin/spi_listener_kill.sh"
        else
            require_prescrpt=0
        fi
    fi
elif [ "$extension" == "py" ] ; then
    destination="/root/ilumi_gateway_trim"
    pre_script="/usr/bin/inputrouter_kill.sh"
    require_prescrpt=1
    require_postscrpt=0
elif [ "$extension" == "bin" ] ; then
    destination="/tmp"
    post_script="/usr/bin/upgrade_using_app.sh /tmp/${filename} &"
    require_prescrpt=0
    require_postscrpt=1
fi

echo "ip = ${host}, source = ${filename}, destination = ${destination}"
get_gateway_password

if [ $require_prescrpt == 1 ] ; then
    SSHPASS="$GW_ROOT_PASS" sshpass -e ssh -o StrictHostKeyChecking=no root@${host} ${pre_script} && exit
fi

SSHPASS="$GW_ROOT_PASS" sshpass -e scp ${filename} root@${host}:/${destination}

# if [ $require_postscrpt == 1 ] ; then
#     SSHPASS="$GW_ROOT_PASS" sshpass -e ssh -o StrictHostKeyChecking=no root@${host} ${post_script} && exit
# fi
