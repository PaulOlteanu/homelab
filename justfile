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

# Format OpenTofu files
[working-directory: 'tofu']
tofu-fmt:
    tofu fmt -recursive

# Deploy NixOS configs (all hosts, or pass e.g. .#o11y)
nixos-deploy *args:
    nix run .#deploy-rs -- --skip-checks {{args}}

# Evaluate NixOS flake without building
nixos-check:
    nix flake check --no-build

# Update NixOS flake inputs
nixos-update:
    nix flake update

# Dry-run Ansible playbook
pve-check:
    ansible-playbook -i ansible/inventory.ini ansible/proxmox-hosts.yml --check --diff

# Apply Ansible playbook
pve-apply:
    ansible-playbook -i ansible/inventory.ini ansible/proxmox-hosts.yml

# SSH into a homelab host
ssh host:
    #!/usr/bin/env bash
    set -euo pipefail
    case "{{host}}" in
        titan1) exec ssh root@192.168.0.200 ;;
        titan2) exec ssh root@192.168.0.201 ;;
        pbs-1)  exec ssh admin@192.168.0.211 ;;
        pbs-2)  exec ssh admin@192.168.0.212 ;;
        *)      exec ssh "admin@{{host}}.lab.paulolteanu.ca" ;;
    esac
