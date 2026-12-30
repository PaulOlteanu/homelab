#!/usr/bin/env bash
set -euo pipefail

if [[ "${1:-}" == "--host" ]]; then
  echo '{}'
  exit 0
fi

repo_root="$(cd "$(dirname "$0")/.." && pwd)"
ssh_args="-o UserKnownHostsFile=${repo_root}/ssh_known_hosts -o UpdateHostKeys=no"

jq --arg ssh_args "$ssh_args" '{
  proxmox: {
    hosts: (.proxmox | keys),
    vars: {
      ansible_user: "root",
      ansible_ssh_common_args: $ssh_args
    }
  },
  pbs: {
    hosts: (.pbs | keys),
    vars: {
      ansible_user: "admin",
      ansible_become: true,
      ansible_ssh_common_args: $ssh_args
    }
  },
  _meta: {
    hostvars: ((.proxmox + .pbs) | map_values({ ansible_host: .ip }))
  }
}' "${repo_root}/hosts.json"
