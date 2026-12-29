# Homelab

Proxmox VE 9 cluster (`titan1` & `titan2`) managed with OpenTofu (`bpg/proxmox`), NixOS (`disko` + `deploy-rs`), Ansible, and Bitwarden Secrets Manager (`bws`).

## Layout
- `flake.nix`: Root Nix flake (NixOS VM configs, `deploy-rs`, `nixos-anywhere`, and pinned `devShell`)
- `hosts.json`: Single source of truth for Proxmox & PBS host IPs and VM IDs (shared by OpenTofu and NixOS)
- `ssh-keys.json`: Single source of truth for SSH public keys (shared by OpenTofu, NixOS, and Ansible)
- `nixos/`: NixOS modules, dashboards, and host configs (`common.nix`, `disko.nix`, `hosts/o11y.nix`, `dashboards/proxmox-ve.json`)
- `tofu/`: OpenTofu configuration (remote AES-GCM encrypted state on Cloudflare R2)
  - `images.tf`: Pinned + SHA512-verified Debian 13 `genericcloud` image on both Proxmox nodes
  - `pbs.tf`: Cross-node Proxmox Backup Server 4 VMs (`pbs-1` on `titan1`, `pbs-2` on `titan2`)
  - `backups.tf`: Client-side encrypted PBS storage and nightly cross-node backup jobs
  - `metrics.tf`: Proxmox VE InfluxDB metric server pointing at `o11y.local` (VictoriaMetrics)
  - `modules/debian-vm/`: Reusable Debian 13 VM module (cloud-init, DHCP/static IP, `.local` mDNS, VLAN-ready)
  - `modules/nixos-vm/`: Hands-off NixOS VM module (`nixos-anywhere` + `disko`)
  - `vms.tf`: Workload VMs (`o11y`)
  - `outputs.tf`: VM IPs, service URLs, and sensitive PBS encryption keys
- `ansible/`: Proxmox VE & PBS host baseline (`titan1`, `titan2`, `pbs-1`, `pbs-2` — SSH keys, APT repos, PBS users/metrics, `node_exporter`, and `systemd-journal-upload`)

## Secrets (`bws`)
OpenTofu recipes (and PBS password bootstrap/rotation in Ansible) expect the following secrets in Bitwarden Secrets Manager (`BWS_ACCESS_TOKEN` set in your shell):
- `AWS_ACCESS_KEY_ID` & `AWS_SECRET_ACCESS_KEY`: Cloudflare R2 credentials for remote state
- `TF_VAR_state_encryption_passphrase`: Passphrase for OpenTofu AES-GCM state encryption (min 16 chars)
- `TF_VAR_proxmox_api_token`: Proxmox API token (`user@realm!tokenid=secret`)
- `TF_VAR_pbs_root_password`: Password for `root@pam` on PBS web UI (used by Ansible when run via `bws run --`)
- `TF_VAR_pbs_backup_password`: Password for `pve-backup@pbs` (used by OpenTofu PBS storage and Ansible)
- `TF_VAR_pbs_encryption_keys` *(optional)*: JSON map of client-side PBS encryption keys (`{"pbs-1": "...", "pbs-2": "..."}`)

## Common Commands
Run `just` to list all recipes (or `nix develop` / `just dev` for the pinned toolchain):
```bash
just tofu-plan
just tofu-apply
just tofu-output
just nixos-deploy              # or: just nixos-deploy .#o11y
just pve-check
just pve-apply                 # or: bws run -- just pve-apply (to bootstrap/rotate PBS passwords)
just ssh o11y                  # also works for titan1, titan2, pbs-1, pbs-2
```
