set shell := ["bash", "-euo", "pipefail", "-c"]

# Show available recipes
default:
    @just --list

# Enter the Nix dev shell
dev:
    nix develop

# Initialize OpenTofu providers and backend
[working-directory: 'tofu']
tofu-init *args:
    bws run -- tofu init {{args}}

# Preview OpenTofu changes
[working-directory: 'tofu']
tofu-plan *args:
    bws run -- tofu plan {{args}}

# Apply OpenTofu changes
[working-directory: 'tofu']
tofu-apply *args:
    bws run -- tofu apply {{args}}

# Show OpenTofu outputs
[working-directory: 'tofu']
tofu-output *args:
    bws run -- tofu output {{args}}

# Validate OpenTofu config
[working-directory: 'tofu']
tofu-validate:
    bws run -- tofu validate

# Format all Nix and OpenTofu files
fmt:
    alejandra .
    tofu -chdir=tofu fmt -recursive

# Deploy NixOS configs (all hosts, or pass e.g. .#o11y)
nixos-deploy *args:
    nix run .#deploy-rs -- --skip-checks {{args}}

# Evaluate NixOS flake without building
nixos-check:
    nix flake check --no-build

# Update NixOS flake inputs
nixos-update:
    nix flake update

# Dry-run Ansible playbook (pass extra args e.g. --limit titan1)
pve-check *args:
    ansible-playbook -i ansible/inventory.ini ansible/proxmox-hosts.yml --check --diff {{args}}

# Apply Ansible playbook (pass extra args e.g. --limit titan1)
pve-apply *args:
    ansible-playbook -i ansible/inventory.ini ansible/proxmox-hosts.yml {{args}}

# Edit SOPS-encrypted NixOS secrets for a host
sops-edit host:
    sops nixos/secrets/{{host}}.yaml

# Check Cloudflare WARP Connector status on edge
warp-status:
    domain=$(jq -er '.domain' hosts.json) && ssh "admin@edge.${domain}" "warp-cli status && warp-cli registration show"

# SSH into a homelab host (pass extra args e.g. `-J admin@edge.lab.paulolteanu.ca` when remote)
[positional-arguments]
ssh host *args:
    #!/usr/bin/env bash
    set -euo pipefail
    host="$1"
    shift
    domain=$(jq -er '.domain' hosts.json)
    if ip=$(jq -er --arg h "$host" '.proxmox[$h].ip' hosts.json 2>/dev/null); then
        exec ssh "root@${ip}" "$@"
    elif ip=$(jq -er --arg h "$host" '.pbs[$h].ip' hosts.json 2>/dev/null); then
        exec ssh "admin@${ip}" "$@"
    elif jq -e --arg h "$host" '.vms | has($h)' hosts.json >/dev/null 2>&1; then
        exec ssh "admin@${host}.${domain}" "$@"
    else
        echo "Unknown host: $host" >&2
        echo "Known hosts: $(jq -r '(.proxmox | keys) + (.pbs | keys) + (.vms | keys) | join(", ")' hosts.json)" >&2
        exit 1
    fi
