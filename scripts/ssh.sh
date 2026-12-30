#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 1 ]]; then
  echo "Usage: $0 <host> [ssh-args...]" >&2
  exit 1
fi

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
hosts_file="${repo_root}/hosts.json"
host="$1"
shift

ssh_opts=(
  -o "UserKnownHostsFile=${repo_root}/ssh_known_hosts"
  -o UpdateHostKeys=no
)

if ip=$(jq -er --arg h "$host" '.proxmox[$h].ip' "$hosts_file" 2>/dev/null); then
  exec ssh "${ssh_opts[@]}" "root@${ip}" "$@"
elif ip=$(jq -er --arg h "$host" '.pbs[$h].ip // .vms[$h].ip' "$hosts_file" 2>/dev/null); then
  exec ssh "${ssh_opts[@]}" "admin@${ip}" "$@"
else
  known=$(jq -r '(.proxmox | keys) + (.pbs | keys) + (.vms | keys) | join(", ")' "$hosts_file")
  echo "Unknown host: $host" >&2
  echo "Known hosts: $known" >&2
  exit 1
fi
