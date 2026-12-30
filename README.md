# Homelab

Proxmox VE 9 cluster (`titan1` & `titan2`) managed with OpenTofu (`bpg/proxmox` + `cloudflare`), NixOS (`disko` + `deploy-rs` + `sops-nix`), Ansible, and Bitwarden Secrets Manager (`bws`).

## Network & Access
- **LAN (`192.168.0.0/24`)**: Personal devices + Proxmox VE (`titan1`, `titan2`) and PBS (`pbs-1`, `pbs-2`)
- **Homelab VLAN 10 (`10.0.10.0/24` + IPv6 `/64`)**: Isolated VM subnet on MikroTik RB5009 (`ether5`/`ether6` tagged to Proxmox VLAN-aware `vmbr0`)
- **Internal DNS & HTTPS (`*.lab.paulolteanu.ca`)**: Private `10.0.10.x` DNS-only records managed on Cloudflare DNS, wildcard Let's Encrypt TLS via Traefik DNS-01 on `edge` (`10.0.10.10`), and private L3 remote access via Cloudflare Mesh (WARP Connector)

## Layout
- `flake.nix`: Root Nix flake (NixOS VM configs, `deploy-rs`, `nixos-anywhere`, `sops-nix`, and pinned `devShell`)
- `hosts.json`: Single source of truth / IPAM & domain for Proxmox, PBS, and VLAN 10 VMs (shared by OpenTofu, NixOS, and `just`)
- `ssh-keys.json`: Single source of truth for SSH public keys (shared by OpenTofu, NixOS, and Ansible)
- `.sops.yaml`: SOPS `age` encryption rules for NixOS secrets
- `nixos/`: NixOS modules, dashboards, encrypted secrets, and host configs
  - `common.nix`, `disko.nix`: Shared VM baseline (`zramSwap`, SSH, `sops-nix`, Harmonia cache)
  - `modules/`: Reusable NixOS modules (`monitoring-agent.nix` for `node_exporter` + `systemd-journal-upload`, `proxy.nix` for host-declared Traefik routes)
  - `hosts/edge.nix`: Traefik reverse proxy (`*.lab.paulolteanu.ca`) + Cloudflare Mesh WARP Connector (`10.0.10.10`)
  - `hosts/o11y.nix`: VictoriaMetrics, VictoriaLogs, Grafana (`10.0.10.20` / `https://grafana.lab.paulolteanu.ca`)
  - `hosts/builder.nix`: `x86_64-linux` Nix remote builder + Harmonia binary cache (`10.0.10.30` / `https://cache.lab.paulolteanu.ca`)
  - `secrets/edge.yaml`: SOPS-encrypted runtime secrets for `edge`
  - `secrets/builder.yaml`: SOPS-encrypted Harmonia binary cache signing key for `builder`
  - `dashboards/proxmox-ve.json`: Provisioned Proxmox VE & PBS Grafana dashboard
- `tofu/`: OpenTofu configuration (remote AES-GCM encrypted state on Cloudflare R2)
  - `providers.tf`, `variables.tf`: Backend, AES-GCM state encryption, providers, and shared locals
  - `proxmox.tf`: Pinned + SHA512-verified Debian 13 `genericcloud` image on both nodes and PVE InfluxDB metric server (`o11y`)
  - `pbs.tf`: Cross-node Proxmox Backup Server 4 VMs (`pbs-1`, `pbs-2`), client-side encrypted PBS storage, and nightly backup jobs
  - `cloudflare.tf`: Cloudflare DNS (`*.lab.paulolteanu.ca` + per-VM `A` records), WARP Connector (`homelab-edge`), `10.0.10.0/24` route, and WARP Split Tunnel
  - `modules/debian-vm/`: Reusable Debian 13 VM module (cloud-init, DHCP/static IP, VLAN-ready)
  - `modules/nixos-vm/`: Hands-off NixOS VM module (`nixos-anywhere` + `disko`)
  - `vms.tf`, `vms/`: Workload VMs (`o11y.tf`, `edge.tf`, `builder.tf`)
  - `outputs.tf`: VM IPs, sensitive PBS encryption keys, and WARP Connector token
- `ansible/`: Proxmox VE & PBS host baseline (`titan1`, `titan2`, `pbs-1`, `pbs-2` — SSH keys & hardening, APT repos, PBS users/metrics, `node_exporter`, and `systemd-journal-upload`)

## Secrets (`bws` & `sops`)
OpenTofu recipes (and PBS password bootstrap/rotation in Ansible) expect these secrets in Bitwarden Secrets Manager (`BWS_ACCESS_TOKEN` set in your shell):
- `AWS_ACCESS_KEY_ID` & `AWS_SECRET_ACCESS_KEY`: Cloudflare R2 credentials for remote state
- `TF_VAR_state_encryption_passphrase`: Passphrase for OpenTofu AES-GCM state encryption (min 16 chars)
- `TF_VAR_proxmox_api_token`: Proxmox API token (`user@realm!tokenid=secret`)
- `TF_VAR_cloudflare_api_token`: Scoped Cloudflare API token (DNS for `paulolteanu.ca` + Cloudflare One / Zero Trust)
- `TF_VAR_pbs_root_password`: Password for `root@pam` on PBS web UI (used by Ansible when run via `bws run --`)
- `TF_VAR_pbs_backup_password`: Password for `pve-backup@pbs` (used by OpenTofu PBS storage and Ansible)
- `TF_VAR_pbs_encryption_keys` *(optional)*: JSON map of client-side PBS encryption keys (`{"pbs-1": "...", "pbs-2": "..."}`)

NixOS runtime secrets live encrypted via `sops-nix`:
- `nixos/secrets/edge.yaml`: Traefik's scoped Cloudflare DNS-01 token and `edge`'s WARP Connector token
- `nixos/secrets/builder.yaml`: Harmonia binary cache signing key

## Remote Nix Builder Setup (per workstation)
`deploy-rs` uses `remoteBuild = false` so tiny VMs like `edge` never compile NixOS closures locally. On each macOS/Linux workstation you deploy from, configure `builder` once as a Nix remote builder:

1. Create a dedicated SSH key readable by `nix-daemon` (`root`) and add its `.pub` key to `ssh-keys.json`:
   ```bash
   sudo ssh-keygen -t ed25519 -N "" -f /etc/nix/builder_ed25519
   sudo ssh-keyscan -t ed25519 builder.lab.paulolteanu.ca | sudo tee -a /etc/ssh/ssh_known_hosts
   ```
2. Add `builder` to `/etc/nix/machines`:
   ```text
   ssh-ng://admin@builder.lab.paulolteanu.ca x86_64-linux /etc/nix/builder_ed25519 4 1 nixos-test,benchmark,big-parallel,kvm - -
   ```
3. Ensure `/etc/nix/nix.conf` includes the builder and Harmonia binary cache, then restart `nix-daemon`:
   ```text
   builders-use-substitutes = true
   builders = @/etc/nix/machines
   extra-substituters = https://cache.lab.paulolteanu.ca
   extra-trusted-public-keys = cache.lab.paulolteanu.ca-1:JdVvnJorFnNixwQER/wT+T2ShB8dWT414AsRY5gXsJ8=
   ```

## Common Commands
Run `just` to list all recipes (or `nix develop` / `just dev` for the pinned toolchain):
```bash
just tofu-plan
just tofu-apply
just tofu-output
just nixos-deploy              # or: just nixos-deploy .#edge / .#o11y / .#builder
just pve-check                 # supports extra args e.g. --limit titan1
just pve-apply                 # or: bws run -- just pve-apply (to bootstrap/rotate PBS passwords)
just ssh o11y                  # also works for edge, builder, titan1, titan2, pbs-1, pbs-2
```
