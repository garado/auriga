#!/usr/bin/env bash
#
# █▀▄▀█ ▄▀█ █▀▀ █░█ █ █▄░█ █▀▀   █▀█ █▀▀ █▀█ █▀█ █▀█ ▀█▀
# █░▀░█ █▀█ █▄▄ █▀█ █ █░▀█ ██▄   █▀▄ ██▄ █▀▀ █▄█ █▀▄ ░█░
#
# TR-100-style machine report, printed on every interactive shell
#
# Copyright © 2024, U.S. Graphics, LLC. BSD-3-Clause License.
# https://github.com/usgraphics/TR-100

set +euo pipefail

# Global variables
MIN_NAME_LEN=5
MAX_NAME_LEN=13

MIN_DATA_LEN=20
MAX_DATA_LEN=32

BORDERS_AND_PADDING=7

# Basic configuration, change as needed
report_title="GETHSEMANE"
last_login_ip_present=0
zfs_present=0
zfs_filesystem="zroot/ROOT/os"

# Utilities
max_length() {
    local max_len=0
    local len

    for str in "$@"; do
        len=${#str}
        if (( len > max_len )); then
            max_len=$len
        fi
    done

    if [ $max_len -lt $MAX_DATA_LEN ]; then
        printf '%s' "$max_len"
    else
        printf '%s' "$MAX_DATA_LEN"
    fi
}

# All data strings must go here
set_current_len() {
    CURRENT_LEN=$(max_length                                     \
        "$report_title"                                          \
        "$os_name"                                               \
        "$os_kernel"                                             \
        "$net_hostname"                                          \
        "$net_machine_ip"                                        \
        "$net_client_ip"                                         \
        "$net_current_user"                                      \
        "$cpu_model"                                             \
        "$cpu_cores_per_socket vCPU(s) / $cpu_sockets Socket(s)" \
        "$cpu_hypervisor"                                        \
        "$cpu_freq GHz"                                          \
        "$cpu_1min_bar_graph"                                    \
        "$cpu_5min_bar_graph"                                    \
        "$cpu_15min_bar_graph"                                   \
        "$zfs_used_gb/$zfs_available_gb GB [$disk_percent%]"     \
        "$disk_bar_graph"                                        \
        "$zfs_health"                                            \
        "$root_used_gb/$root_total_gb GB [$disk_percent%]"       \
        "${mem_used_gb}/${mem_total_gb} GiB [${mem_percent}%]"   \
        "${mem_bar_graph}"                                       \
        "$last_login_time"                                       \
        "$last_login_ip"                                         \
        "$last_login_ip"                                         \
        "$sys_uptime"                                            \
        "$svc_dawarich"                                          \
        "$svc_silverbullet"                                      \
        "$svc_paperless"                                         \
        "$svc_homebox"                                           \
        "$syncthing_status"                                      \
        "$restic_cloud_status"                                   \
        "$restic_blackreach_status"                              \
        "$blackreach_usage"                                      \
        "$site_utils_status"                                     \
    )
}

PRINT_HEADER() {
    local length=$((CURRENT_LEN+MAX_NAME_LEN+BORDERS_AND_PADDING))

    local top="┌"
    local bottom="├"
    for (( i = 0; i < length - 2; i++ )); do
        top+="┬"
        bottom+="┴"
    done
    top+="┐"
    bottom+="┤"

    printf '%s\n' "$top"
    printf '%s\n' "$bottom"
}

PRINT_CENTERED_DATA() {
    local max_len=$((CURRENT_LEN+MAX_NAME_LEN-BORDERS_AND_PADDING))
    local text="$1"
    local total_width=$((max_len + 12))

    local text_len=${#text}
    local padding_left=$(( (total_width - text_len) / 2 ))
    local padding_right=$(( total_width - text_len - padding_left ))

    printf "│%${padding_left}s%s%${padding_right}s│\n" "" "$text" ""
}

PRINT_DIVIDER() {
    # either "top" or "bottom", no argument means middle divider
    local side="$1"
    case "$side" in
        "top")
            local left_symbol="├"
            local middle_symbol="┬"
            local right_symbol="┤"
            ;;
        "bottom")
            local left_symbol="└"
            local middle_symbol="┴"
            local right_symbol="┘"
            ;;
        *)
            local left_symbol="├"
            local middle_symbol="┼"
            local right_symbol="┤"
    esac

    local length=$((CURRENT_LEN+MAX_NAME_LEN+BORDERS_AND_PADDING))
    local divider="$left_symbol"
    for (( i = 0; i < length - 3; i++ )); do
        divider+="─"
        if [ "$i" -eq 14 ]; then
            divider+="$middle_symbol"
        fi
    done
    divider+="$right_symbol"
    printf '%s\n' "$divider"
}

PRINT_DATA() {
    local name="$1"
    local data="$2"
    local max_data_len=$CURRENT_LEN

    # Pad name
    local name_len=${#name}
    if (( name_len < MIN_NAME_LEN )); then
        name=$(printf "%-${MIN_NAME_LEN}s" "$name")
    elif (( name_len > MAX_NAME_LEN )); then
        name=$(echo "$name" | cut -c 1-$((MAX_NAME_LEN-3)))...
    else
        name=$(printf "%-${MAX_NAME_LEN}s" "$name")
    fi

    # Truncate or pad data
    local data_len=${#data}
    if (( data_len >= MAX_DATA_LEN || data_len == MAX_DATA_LEN-1 )); then
        data=$(echo "$data" | cut -c 1-$((MAX_DATA_LEN-3-2)))...
    else
        data=$(printf "%-${max_data_len}s" "$data")
    fi

    printf "│ %-${MAX_NAME_LEN}s │ %s │\n" "$name" "$data"
}

PRINT_FOOTER() {
    local length=$((CURRENT_LEN+MAX_NAME_LEN+BORDERS_AND_PADDING))
    local footer="└"
    for (( i = 0; i < length - 3; i++ )); do
        footer+="─"
        if [ "$i" -eq 14 ]; then
            footer+="┴"
        fi
    done
    footer+="┘"
    printf '%s\n' "$footer"
}

bar_graph() {
    local percent
    local num_blocks
    local width=$CURRENT_LEN
    local graph=""
    local used=$1
    local total=$2

    if (( total == 0 )); then
        percent=0
    else
        percent=$(awk -v used="$used" -v total="$total" 'BEGIN { printf "%.2f", (used / total) * 100 }')
    fi

    num_blocks=$(awk -v percent="$percent" -v width="$width" 'BEGIN { printf "%d", (percent / 100) * width }')

    for (( i = 0; i < num_blocks; i++ )); do
        graph+="█"
    done
    for (( i = num_blocks; i < width; i++ )); do
        graph+="░"
    done
    printf "%s" "${graph}"
}

get_ip_addr() {
    # Initialize variables
    ipv4_address=""
    ipv6_address=""

    # Check if ifconfig command exists
    if command -v ifconfig &> /dev/null; then
        # Try to get IPv4 address using ifconfig
        ipv4_address=$(ifconfig | awk '
            /^[a-z]/ {iface=$1}
            iface != "lo:" && iface !~ /^docker/ && /inet / && !found_ipv4 {found_ipv4=1; print $2}')

        # If IPv4 address not available, try IPv6 using ifconfig
        if [ -z "$ipv4_address" ]; then
            ipv6_address=$(ifconfig | awk '
                /^[a-z]/ {iface=$1}
                iface != "lo:" && iface !~ /^docker/ && /inet6 / && !found_ipv6 {found_ipv6=1; print $2}')
        fi
    elif command -v ip &> /dev/null; then
        # Try to get IPv4 address using ip addr
        ipv4_address=$(ip -o -4 addr show | awk '
            $2 != "lo" && $2 !~ /^docker/ {split($4, a, "/"); if (!found_ipv4++) print a[1]}')

        # If IPv4 address not available, try IPv6 using ip addr
        if [ -z "$ipv4_address" ]; then
            ipv6_address=$(ip -o -6 addr show | awk '
                $2 != "lo" && $2 !~ /^docker/ {split($4, a, "/"); if (!found_ipv6++) print a[1]}')
        fi
    fi

    # If neither IPv4 nor IPv6 address is available, assign "No IP found"
    if [ -z "$ipv4_address" ] && [ -z "$ipv6_address" ]; then
        ip_address="No IP found"
    else
        # Prioritize IPv4 if available, otherwise use IPv6
        ip_address="${ipv4_address:-$ipv6_address}"
    fi

    printf '%s' "$ip_address"
}

# gethsemane-specific: per-service status
get_service_status() {
    local name="$1"
    local units total up
    units=$(systemctl list-units --type=service --all --no-legend --plain "podman-${name}*.service" 2>/dev/null)
    total=$(printf '%s\n' "$units" | grep -c .)
    if [ "$total" -eq 0 ]; then
        printf 'not found'
        return
    fi
    up=$(printf '%s\n' "$units" | awk '$3=="active" && $4=="running" {c++} END{print c+0}')
    if [ "$up" -eq "$total" ]; then
        printf 'up'
    else
        printf '%s/%s up' "$up" "$total"
    fi
}

# gethsemane-specific: syncthing overall completion via local REST API
get_syncthing_status() {
    local config_path="/home/vessel/.config/syncthing/config.xml"
    if [ ! -r "$config_path" ]; then
        printf 'config unreadable'
        return
    fi
    local key
    key=$(grep -oP '(?<=<apikey>)[^<]+' "$config_path")
    local completion
    completion=$(curl -s --max-time 2 -H "X-API-Key: $key" http://127.0.0.1:8384/rest/db/completion | jq -r '.completion // empty')
    if [ -z "$completion" ]; then
        printf 'unreachable'
    elif awk -v c="$completion" 'BEGIN{exit !(c>=100)}'; then
        printf 'up to date'
    else
        printf '%s%% synced' "$completion"
    fi
}

# gethsemane-specific: blackreach HDD usage, only meaningful if actually mounted
get_blackreach_usage() {
    if ! mountpoint -q /mnt/blackreach 2>/dev/null; then
        printf 'not mounted'
        return
    fi
    local used total used_gb total_gb percent
    used=$(df -m /mnt/blackreach | awk 'NR==2 {print $3}')
    total=$(df -m /mnt/blackreach | awk 'NR==2 {print $2}')
    used_gb=$(awk -v u="$used" 'BEGIN { printf "%.1f", u / 1024 }')
    total_gb=$(awk -v t="$total" 'BEGIN { printf "%.1f", t / 1024 }')
    percent=$(awk -v u="$used" -v t="$total" 'BEGIN { if (t == 0) { print 0 } else { printf "%.0f", (u / t) * 100 } }')
    printf '%s/%s GB [%s%%]' "$used_gb" "$total_gb" "$percent"
}

# gethsemane-specific: last run of a systemd timer-triggered unit
get_unit_run_status() {
    local unit="$1"
    local loaded active result start when
    loaded=$(systemctl show "$unit" -p LoadState --value 2>/dev/null)
    if [ "$loaded" != "loaded" ]; then
        printf 'not found'
        return
    fi
    active=$(systemctl show "$unit" -p ActiveState --value 2>/dev/null)
    if [ "$active" = "active" ] || [ "$active" = "activating" ]; then
        printf 'running'
        return
    fi
    start=$(systemctl show "$unit" -p ExecMainStartTimestamp --value 2>/dev/null)
    if [ -z "$start" ]; then
        printf 'never run'
        return
    fi
    result=$(systemctl show "$unit" -p Result --value 2>/dev/null)
    when=$(date -d "$start" +%m/%d 2>/dev/null || echo "?")
    printf '%s (%s)' "$result" "$when"
}

# Operating System Information
source /etc/os-release
os_name="${ID^} ${VERSION} ${VERSION_CODENAME^}"
os_kernel=$({ uname; uname -r; } | tr '\n' ' ')

# Network Information
net_current_user=$(whoami)
if ! [ "$(command -v hostname)" ]; then
    net_hostname=$(grep -w "$(uname -n)" /etc/hosts | awk '{print $2}' | head -n 1)
else
    net_hostname=$(hostname -f)
fi

if [ -z "$net_hostname" ]; then net_hostname="Not Defined"; fi

net_machine_ip=$(get_ip_addr)
net_client_ip=$(who am i | awk '{print $5}' | tr -d '()')
if [ -z "$net_client_ip" ]; then
    net_client_ip="Not connected"
fi
net_dns_ip=($(grep '^nameserver [0-9.]' /etc/resolv.conf | awk '{print $2}'))

# CPU Information
cpu_model="$(lscpu | grep 'Model name' | grep -v 'BIOS' | cut -f 2 -d ':' | awk '{print $1 " "  $2 " " $3 " " $4}')"
cpu_hypervisor="$(lscpu | grep 'Hypervisor vendor' | cut -f 2 -d ':' | awk '{$1=$1}1')"
if [ -z "$cpu_hypervisor" ]; then
    cpu_hypervisor="Bare Metal"
fi

cpu_cores="$(nproc --all)"
cpu_cores_per_socket="$(lscpu | grep 'Core(s) per socket' | cut -f 2 -d ':'| awk '{$1=$1}1')"
cpu_sockets="$(lscpu | grep 'Socket(s)' | cut -f 2 -d ':' | awk '{$1=$1}1')"
cpu_freq="$(grep 'cpu MHz' /proc/cpuinfo | cut -f 2 -d ':' | awk 'NR==1 { printf "%.2f", $1 / 1000 }')" # Convert from M to G units

load_avg_1min=$(uptime | awk -F'load average: ' '{print $2}' | cut -d ',' -f1 | tr -d ' ')
load_avg_5min=$(uptime | awk -F'load average: ' '{print $2}' | cut -d ',' -f2 | tr -d ' ')
load_avg_15min=$(uptime| awk -F'load average: ' '{print $2}' | cut -d ',' -f3 | tr -d ' ')

# Memory Information
mem_total=$(grep 'MemTotal' /proc/meminfo | awk '{print $2}')
mem_available=$(grep 'MemAvailable' /proc/meminfo | awk '{print $2}')
mem_used=$((mem_total - mem_available))
mem_percent=$(awk -v used="$mem_used" -v total="$mem_total" 'BEGIN { printf "%.2f", (used / total) * 100 }')
mem_percent=$(printf "%.2f" "$mem_percent")
mem_total_gb=$(echo "$mem_total" | awk '{ printf "%.2f", $1 / (1024 * 1024) }') # (From Ki to Gi units)
mem_available_gb=$(echo "$mem_available" | awk '{ printf "%.2f", $1 / (1024 * 1024) }') # (From Ki to Gi units) Not used currently
mem_used_gb=$(echo "$mem_used" | awk '{ printf "%.2f", $1 / (1024 * 1024) }')

# Disk Information
if [ "$(command -v zfs)" ] && [ "$(grep -q "zfs" /proc/mounts)" ]; then
    zfs_present=1
    zfs_health=$(zpool status -x zroot | grep -q "is healthy" && echo  "HEALTH O.K.")
    zfs_available=$(zfs get -o value -Hp available "$zfs_filesystem")
    zfs_used=$(zfs get -o value -Hp used "$zfs_filesystem")
    zfs_available_gb=$(echo "$zfs_available" | awk '{ printf "%.2f", $1 / (1024 * 1024 * 1024) }') # (To G units)
    zfs_used_gb=$(echo "$zfs_used" | awk '{ printf "%.2f", $1 / (1024 * 1024 * 1024) }') # (To G units)
    disk_percent=$(awk -v used="$zfs_used" -v available="$zfs_available" 'BEGIN { printf "%.2f", (used / available) * 100 }')
else
    # Thanks https://github.com/AnarchistHoneybun
    root_partition="/"
    root_used=$(df -m "$root_partition" | awk 'NR==2 {print $3}')
    root_total=$(df -m "$root_partition" | awk 'NR==2 {print $2}')
    root_total_gb=$(awk -v total="$root_total" 'BEGIN { printf "%.2f", total / 1024 }')
    root_used_gb=$(awk -v used="$root_used" 'BEGIN { printf "%.2f", used / 1024 }')
    disk_percent=$(awk -v used="$root_used" -v total="$root_total" 'BEGIN { printf "%.2f", (used / total) * 100 }')
fi

# Last login and Uptime
# nixpkgs' shadow doesn't build lastlog, so use `last` (util-linux) instead:
# line 1 is the current (still-active) session, line 2 is the previous login.
prev_login=$(last -n 2 "$USER" 2>/dev/null | awk 'NR==2')
last_login_ip=$(echo "$prev_login" | awk '{print $3}')

if [ -z "$prev_login" ]; then
    last_login_time="Never logged in"
elif [[ "$last_login_ip" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    last_login_ip_present=1
    last_login_time=$(echo "$prev_login" | awk '{print $4, $5, $6, $7}')
else
    last_login_ip=""
    last_login_time=$(echo "$prev_login" | awk '{print $3, $4, $5, $6}')
fi

sys_uptime=$(uptime -p | sed 's/up\s*//; s/\s*day\(s*\)/d/; s/\s*hour\(s*\)/h/; s/\s*minute\(s*\)/m/')

# gethsemane-specific services
svc_dawarich=$(get_service_status "dawarich")
svc_silverbullet=$(get_service_status "silverbullet")
svc_paperless=$(get_service_status "paperless")
svc_homebox=$(get_service_status "homebox")
syncthing_status=$(get_syncthing_status)
restic_cloud_status=$(get_unit_run_status "restic-backups-daily-cloud.service")
restic_blackreach_status=$(get_unit_run_status "restic-backups-daily-local.service")
restic_hellene_status=$(get_unit_run_status "restic-backups-daily-hellene.service")
blackreach_usage=$(get_blackreach_usage)
site_utils_status=$(get_unit_run_status "site-utils-deploy.service")

# Set current length before graphs get calculated
set_current_len

# Create graphs
cpu_1min_bar_graph=$(bar_graph "$load_avg_1min" "$cpu_cores")
cpu_5min_bar_graph=$(bar_graph "$load_avg_5min" "$cpu_cores")
cpu_15min_bar_graph=$(bar_graph "$load_avg_15min" "$cpu_cores")

mem_bar_graph=$(bar_graph "$mem_used" "$mem_total")

if [ $zfs_present -eq 1 ]; then
    disk_bar_graph=$(bar_graph "$zfs_used" "$zfs_available")
else
    disk_bar_graph=$(bar_graph "$root_used" "$root_total")
fi

# Machine Report
print_report() {
    PRINT_HEADER
    PRINT_CENTERED_DATA "$report_title"
    PRINT_CENTERED_DATA "TR-100 MACHINE REPORT"
    PRINT_DIVIDER "top"
    PRINT_DATA "OS" "$os_name"
    PRINT_DATA "KERNEL" "$os_kernel"
    PRINT_DIVIDER
    PRINT_DATA "HOSTNAME" "$net_hostname"
    PRINT_DATA "MACHINE IP" "$net_machine_ip"
    PRINT_DATA "CLIENT  IP" "$net_client_ip"

    for dns_num in "${!net_dns_ip[@]}"; do
        PRINT_DATA "DNS  IP $(($dns_num + 1))" "${net_dns_ip[dns_num]}"
    done

    PRINT_DATA "USER" "$net_current_user"
    PRINT_DIVIDER
    PRINT_DATA "PROCESSOR" "$cpu_model"
    PRINT_DATA "CORES" "$cpu_cores_per_socket vCPU(s) / $cpu_sockets Socket(s)"
    PRINT_DATA "HYPERVISOR" "$cpu_hypervisor"
    PRINT_DATA "CPU FREQ" "$cpu_freq GHz"
    PRINT_DATA "LOAD  1m" "$cpu_1min_bar_graph"
    PRINT_DATA "LOAD  5m" "$cpu_5min_bar_graph"
    PRINT_DATA "LOAD 15m" "$cpu_15min_bar_graph"

    if [ $zfs_present -eq 1 ]; then
        PRINT_DIVIDER
        PRINT_DATA "VOLUME" "$zfs_used_gb/$zfs_available_gb GB [$disk_percent%]"
        PRINT_DATA "DISK USAGE" "$disk_bar_graph"
        PRINT_DATA "ZFS HEALTH" "$zfs_health"
    else
        PRINT_DIVIDER
        PRINT_DATA "VOLUME" "$root_used_gb/$root_total_gb GB [$disk_percent%]"
        PRINT_DATA "DISK USAGE" "$disk_bar_graph"
    fi

    PRINT_DIVIDER
    PRINT_DATA "MEMORY" "${mem_used_gb}/${mem_total_gb} GiB [${mem_percent}%]"
    PRINT_DATA "USAGE" "${mem_bar_graph}"

    PRINT_DIVIDER
    PRINT_DATA "DAWARICH" "$svc_dawarich"
    PRINT_DATA "SILVERBULLET" "$svc_silverbullet"
    PRINT_DATA "PAPERLESS" "$svc_paperless"
    PRINT_DATA "HOMEBOX" "$svc_homebox"
    PRINT_DATA "SYNCTHING" "$syncthing_status"
    PRINT_DATA "BACKUP B2" "$restic_cloud_status"
    PRINT_DATA "BACKUP HDD" "$restic_blackreach_status"
    PRINT_DATA "BACKUP OFFSITE" "$restic_hellene_status"
    PRINT_DATA "HDD USAGE" "$blackreach_usage"
    PRINT_DATA "SITE UTILS" "$site_utils_status"

    PRINT_DIVIDER
    PRINT_DATA "LAST LOGIN" "$last_login_time"

    if [ $last_login_ip_present -eq 1 ]; then
        PRINT_DATA "" "$last_login_ip"
    fi

    PRINT_DATA "UPTIME" "$sys_uptime"
    PRINT_DIVIDER "bottom"
}

# Center the whole box horizontally in the terminal
box_width=$((CURRENT_LEN+MAX_NAME_LEN+BORDERS_AND_PADDING))
term_width=$(tput cols 2>/dev/null || echo "$box_width")
left_pad=$(( (term_width - box_width) / 2 ))
if (( left_pad < 0 )); then
    left_pad=0
fi

while IFS= read -r line; do
    printf '%*s%s\n' "$left_pad" "" "$line"
done < <(print_report)
