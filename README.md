# Utility Scripts

Personal utility repo for gateway access, file transfer, RTT log capture,
firmware-update trigger commands, and EIS email/data report generation.

The scripts in this repo are copies for version control. Your existing local
commands remain in their current paths such as `/usr/bin`, `/home/jay`, and
project folders.

## Repository Layout

```text
Utility/
├── python/
│   └── report_generator_enhanced.py
└── scripts/
    ├── firmware_update.sh
    ├── gwscp
    ├── gwssh
    ├── rtt_logs.sh
    ├── scp.sh
    └── ssh.sh
```

## Source Paths Used

These files were copied into the repo from the current machine:

```text
/home/jay/report_generator_enhanced.py                    -> python/report_generator_enhanced.py
/usr/bin/rtt_logs.sh                                      -> scripts/rtt_logs.sh
/usr/bin/ssh.sh                                           -> scripts/ssh.sh
/usr/bin/scp.sh                                           -> scripts/scp.sh
/usr/bin/gwssh                                            -> scripts/gwssh
/usr/bin/gwscp                                            -> scripts/gwscp
/home/jay/work/ilumi_gateway_trim/firmware_update.sh      -> scripts/firmware_update.sh
```

Most scripts are copied from the current machine. `ssh.sh` and `scp.sh` were
updated to avoid a hardcoded password: on first run they ask for the gateway
root password and save it locally for later runs.

## Dependencies

Common packages:

```bash
sudo apt-get install -y sshpass netcat-openbsd pv
```

RTT logging additionally needs SEGGER J-Link tools available in `PATH`:

```bash
JLinkGDBServerCLExe
```

Python report generation uses only Python standard library modules.

## Install Options

Run directly from the repo:

```bash
cd /home/jay/work/Utility
python3 python/report_generator_enhanced.py ~/Downloads/EIS_TEST
scripts/rtt_logs.sh ~/rtt_logs/device_name
scripts/ssh.sh 192.168.31.228
scripts/scp.sh 192.168.31.228 spi_listener
scripts/gwssh 7373F7AB50E7
scripts/gwscp get 7373F7AB50E7 /root/logread.txt ~/Desktop/
scripts/firmware_update.sh 29660
```

Or copy scripts into a `PATH` directory:

```bash
sudo cp scripts/rtt_logs.sh /usr/bin/
sudo cp scripts/ssh.sh /usr/bin/
sudo cp scripts/scp.sh /usr/bin/
sudo cp scripts/gwssh /usr/bin/
sudo cp scripts/gwscp /usr/bin/
sudo cp scripts/firmware_update.sh /usr/bin/
```

## Credentials And Environment

Local gateway scripts `ssh.sh` and `scp.sh` read the gateway root password from
`GW_ROOT_PASS` if set. Otherwise they read it from:

```text
${XDG_CONFIG_HOME:-$HOME/.config}/utility/gateway_root_pass
```

If that file does not exist, they prompt once, save the password there, and set
permissions to `600`. Override the saved-password location with
`GW_ROOT_PASS_FILE`.

Reset saved password:

```bash
rm -f ~/.config/utility/gateway_root_pass
```

Remote gateway tunnel scripts `gwssh` and `gwscp` prompt for gateway root
password unless `GW_ROOT_PASS` is set.

For remote gateway tunnel scripts:

```bash
export STARGATE_USER=ubuntu
export STARGATE_HOST=stargate.ilumisolutions.net
export STARGATE_KEY=~/.ssh/stargate_development.pem
export TUNNEL_GET_PORT=/usr/bin/get_port_number.sh
export GATEWAY_USER=root
```

Defaults are already set in `gwssh` and `gwscp`, so these only need to be
overridden when using a different server/key/user.

## `python/report_generator_enhanced.py`

Parses EIS `.txt` files or directories and prints grouped reports for:

- AQI
- LSD
- MicroPost
- Node
- Motion

It supports concatenated JSON objects in the data files and recursively scans
directories.

Usage:

```bash
python3 python/report_generator_enhanced.py <path1> [path2] ...
```

Examples:

```bash
python3 python/report_generator_enhanced.py ~/Downloads/EIS_TEST
python3 python/report_generator_enhanced.py ~/Downloads/EIS_TEST > ~/9724_EMAIL.log
python3 python/report_generator_enhanced.py ~/Downloads/EIS_TEST/**/*.txt
python3 python/report_generator_enhanced.py eis_aqi_data.txt eis_motion_data.txt
```

Supported record identification:

```text
AQI        aggregateType + co2Value
LSD        lsd1_0 / lsd2_0
MICROPOST  microPost
NODE       nodeState / NodeState
MOTION     typeCode=MOTION, motionSensor, motionValue, motion_count, motionCount
```

Motion report includes both motion value and motion count when available.

## `scripts/rtt_logs.sh`

Captures live SEGGER RTT logs through J-Link without halting the target CPU,
which is safer for BLE/SoftDevice devices.

Usage:

```bash
scripts/rtt_logs.sh [output_file_base]
```

Examples:

```bash
scripts/rtt_logs.sh
scripts/rtt_logs.sh ~/rtt_logs/133A
```

Behavior:

- Prompts for nRF target: `nRF52832_xxAA` or `nRF52840_xxAA`.
- Auto-detects connected J-Link probes.
- Starts `JLinkGDBServerCLExe` with `-nohalt`.
- Connects to RTT using `nc`.
- Adds timestamps in format `[DD-MM-YYYY HH:MM:SS:MS]`.
- If an output base is provided, saves to `<base>_DD-MM-YYYY_HH-MM-SS.log`.

## `scripts/ssh.sh`

Local gateway SSH helper. It can either open an interactive shell or capture
`logread -f` to a timestamped local file.

Usage:

```bash
scripts/ssh.sh <gateway-ip> [log_file_base]
```

Examples:

```bash
scripts/ssh.sh 192.168.31.228
scripts/ssh.sh 192.168.31.228 eis_gw_bsp
GW_ROOT_PASS='password' scripts/ssh.sh 192.168.31.228 eis_gw_bsp
```

When `log_file_base` is provided, it creates:

```text
<log_file_base>_DD-MM-YYYY_HH-MM-SS.log
```

## `scripts/scp.sh`

Local gateway SCP/deploy helper for common gateway files.

Usage:

```bash
scripts/scp.sh <gateway-ip> <file>
```

Examples:

```bash
scripts/scp.sh 192.168.31.228 spi_listener
scripts/scp.sh 192.168.31.228 exec_schedule
scripts/scp.sh 192.168.31.228 firmware_update.sh
scripts/scp.sh 192.168.31.228 script.py
scripts/scp.sh 192.168.31.228 parse_application.bin
```

Destination rules:

```text
spi_listener / exec_schedule / .sh  -> /usr/bin
.py                                 -> /root/ilumi_gateway_trim
.bin                                -> /tmp
```

For `spi_listener`, it runs `/usr/bin/spi_listener_kill.sh` before transfer.
For `.py`, it runs `/usr/bin/inputrouter_kill.sh` before transfer.

## `scripts/gwssh`

Remote gateway SSH through Stargate tunnel using gateway MAC address.

Usage:

```bash
scripts/gwssh <gateway-mac>
```

Examples:

```bash
scripts/gwssh 7373F7AB50E7
scripts/gwssh 73:73:F7:AB:50:E7
GW_ROOT_PASS='password' scripts/gwssh 7373F7AB50E7
```

Flow:

- Normalizes MAC to lowercase 12-hex format.
- Uses Stargate server to resolve tunnel port.
- Connects to gateway root shell through SSH `ProxyCommand`.
- Prompts for gateway root password unless `GW_ROOT_PASS` is set.

## `scripts/gwscp`

Remote gateway SCP through Stargate tunnel using gateway MAC address.

Usage:

```bash
scripts/gwscp get <gateway-mac> [gateway-src-path|file-number] [local-dst-path]
scripts/gwscp put <gateway-mac> <local-src-path> [gateway-dst-path]
```

Examples:

```bash
scripts/gwscp get 7373F7AB50E7 /root/gateway.log ~/Desktop/
scripts/gwscp get 7373F7AB50E7
scripts/gwscp get 7373F7AB50E7 2
scripts/gwscp put 7373F7AB50E7 ~/Desktop/new.conf /root/
GW_ROOT_PASS='password' scripts/gwscp get 7373F7AB50E7 /root/logread.txt ~/Desktop/
```

Behavior:

- `get` with no path lists regular files from gateway `/root` and prompts for a
  selection.
- `get <number>` downloads the selected `/root` file by list index.
- Uses `pv` to show transfer progress.
- Prompts for gateway root password unless `GW_ROOT_PASS` is set.

## `scripts/firmware_update.sh`

Triggers an OTA firmware update from the gateway itself by sending
`MSG_CMD_FIRMWARE_UPGRADE` (`cmd=24`) to the local gateway TCP socket.

Usage:

```bash
scripts/firmware_update.sh <device_id> [port]
```

Examples:

```bash
scripts/firmware_update.sh 1234
scripts/firmware_update.sh 0x4D2
scripts/firmware_update.sh 0x9B0B 6061
```

Behavior:

- Accepts decimal or hex device ID.
- Auto-scans localhost ports `6060` to `6070` if port is omitted.
- Sends:

```json
#[{"type":1,"cmd":24,"payload":{"device_id":DEVICE_ID}}]#
```

Monitor update progress on the gateway:

```bash
logread -f | grep -i update
```

## Security Notes

- Do not commit private keys, passwords, `.pem` files, logs, firmware binaries,
  or generated reports.
- `ssh.sh` and `scp.sh` save the gateway password locally at runtime. The saved
  password file is not part of this repo.
- `.gitignore` excludes common generated outputs such as logs, Excel files,
  firmware images, zip/tar archives, and Python cache files.
- Prefer environment variables or secure prompts for credentials.

## Maintenance Notes

If a local script in `/usr/bin` changes and should be versioned here, copy it
back into this repo manually and review for secrets before committing:

```bash
cp /usr/bin/rtt_logs.sh scripts/rtt_logs.sh
cp /usr/bin/ssh.sh scripts/ssh.sh
cp /usr/bin/scp.sh scripts/scp.sh
cp /usr/bin/gwssh scripts/gwssh
cp /usr/bin/gwscp scripts/gwscp
cp /home/jay/work/ilumi_gateway_trim/firmware_update.sh scripts/firmware_update.sh
cp /home/jay/report_generator_enhanced.py python/report_generator_enhanced.py
```

Before pushing:

```bash
rg -n "password|passwd|sshpass -p|token|secret|PRIVATE|BEGIN|pem|KEY|PASS" .
git status --short
```
