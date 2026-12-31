set shell := ["bash", "-euo", "pipefail", "-c"]

# Show available recipes
default:
    @just --list

# Enter the Nix dev shell in fish
dev:
    nix develop -c fish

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

# Format all Nix, OpenTofu, and shell files
fmt:
    alejandra .
    tofu -chdir=tofu fmt -recursive
    shfmt -w -i 2 -ci scripts/ nixos/services/warp-connector/warp-connector-setup.sh ansible/inventory.sh

# Deploy NixOS configs (all hosts, or pass e.g. .#o11y)
nixos-deploy *args:
    nix run .#deploy-rs -- --skip-checks {{args}}

# Evaluate NixOS flake and lint shell scripts
nixos-check:
    nix flake check

# Update NixOS flake inputs
nixos-update:
    nix flake update

# Dry-run Ansible playbooks (pass extra args e.g. --limit pbs or --limit titan1)
ansible-check *args:
    ansible-playbook -i ansible/inventory.sh ansible/site.yml --check --diff {{args}}

# Apply Ansible playbooks (pass extra args e.g. --limit pbs or --limit titan1)
ansible-apply *args:
    ansible-playbook -i ansible/inventory.sh ansible/site.yml {{args}}

# Edit SOPS-encrypted NixOS secrets for a host
sops-edit host:
    sops nixos/secrets/{{host}}.yaml

# Pre-generate an SSH host key in SOPS (and update ssh_known_hosts + .sops.yaml) for a new NixOS VM
sops-gen-host-key host:
    ./scripts/sops-gen-host-key.sh {{host}}

# Check Cloudflare WARP Connector status on edge
warp-status:
    ./scripts/ssh.sh edge "warp-cli status && warp-cli registration show"

# SSH into a homelab host (pass extra args e.g. `-J admin@10.0.10.10` when remote)
[positional-arguments]
ssh host *args:
    ./scripts/ssh.sh "$@"
