#!/bin/bash
set -euo pipefail

# Keep the mounted secret under /root, outside the public API user's reach.
password_file=/root/pdm-secrets/root-password
if [[ -e "$password_file" ]]; then
    mapfile -t password_lines < "$password_file"
    if ((${#password_lines[@]} != 1)); then
        echo 'The PDM root password secret must contain exactly one line' >&2
        exit 1
    fi
    password=${password_lines[0]%$'\r'}
    if [[ -z "$password" ]]; then
        echo 'The PDM root password secret must not be empty' >&2
        exit 1
    fi
    printf 'root:%s\n' "$password" | chpasswd
    unset password password_lines
fi

pids=()
cleanup() {
    if (("${#pids[@]}")); then
        kill "${pids[@]}" 2>/dev/null || true
        wait
    fi
}
trap cleanup EXIT
trap 'exit 0' TERM INT

# Docker has no system journal. Send PDM's syslog messages to the container log.
printf '%s\n' 'module(load="imuxsock")' '*.* /dev/stdout' > /run/pdm-rsyslog.conf
rsyslogd -n -iNONE -f /run/pdm-rsyslog.conf &
pids+=("$!")
for ((attempt = 0; attempt < 50; attempt++)); do
    [[ -S /dev/log ]] && break
    kill -0 "${pids[0]}"
    sleep 0.1
done
if [[ ! -S /dev/log ]]; then
    echo 'Timed out waiting for the syslog socket' >&2
    exit 1
fi

/usr/libexec/proxmox/proxmox-datacenter-privileged-api setup
install -d -m 0750 -o www-data -g www-data /var/log/proxmox-datacenter-manager/tasks
/usr/libexec/proxmox/proxmox-datacenter-privileged-api &
pids+=("$!")

setpriv --reuid=www-data --regid=www-data --init-groups \
    /usr/libexec/proxmox/proxmox-datacenter-api &
pids+=("$!")

wait -n "${pids[@]}"
