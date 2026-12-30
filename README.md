# Homelab

Proxmox VE 9 cluster (`titan1` & `titan2`) managed with OpenTofu (`bpg/proxmox` + `cloudflare`), NixOS (`disko` + `deploy-rs` + `sops-nix`), Ansible, and Bitwarden Secrets Manager (`bws`).

## Network & Access
- **LAN (`192.168.0.0/24`)**: Personal devices + Proxmox VE (`titan1`, `titan2`) and PBS (`pbs-1`, `pbs-2`)
- **Homelab VLAN 10 (`10.0.10.0/24` + IPv6 `/64`)**: Isolated VM subnet on MikroTik RB5009 (`ether5`/`ether6` tagged to Proxmox VLAN-aware `vmbr0`)
- **Internal DNS & HTTPS (`*.lab.paulolteanu.ca`)**: Private `10.0.10.x` DNS-only records managed on Cloudflare DNS, wildcard Let's Encrypt TLS via Traefik DNS-01 on `edge` (`10.0.10.10`), and private L3 remote access via Cloudflare Mesh (WARP Connector)

## Layout
- `flake.nix`: Root Nix flake (NixOS VM configs, `deploy-rs`, `nixos-anywhere`, `sops-nix`, and pinned `devShell`)
- `hosts.json`: Single source of truth / IPAM & domain for Proxmox, PBS, and VLAN 10 VMs (shared by OpenTofu, NixOS, Ansible, and `just`)
- `ssh-keys.json`: Single source of truth for SSH public keys (shared by OpenTofu, NixOS, and Ansible)
- `ssh_known_hosts`: Tracked SSH host public keys for all PVE, PBS, and NixOS hosts (used by `deploy-rs`, Ansible, and `just ssh`)
- `.sops.yaml`: SOPS `age` encryption rules for NixOS secrets
- `scripts/`: Standalone `shellcheck`/`shfmt`-checked helper scripts (`ssh.sh`, `sops-gen-host-key.sh`, `nixos-install.sh`)
- `nixos/`: NixOS modules, dashboards, encrypted secrets, and host configs
  - `common.nix`, `disko.nix`: Shared VM baseline (`zramSwap`, SSH, `sops-nix`, Harmonia cache)
  - `modules/`: Reusable NixOS modules (`monitoring-agent.nix` for `node_exporter` + `systemd-journal-upload`, `proxy.nix` for host-declared Traefik routes & Homepage cards)
  - `hosts/edge.nix`: Traefik reverse proxy (`*.lab.paulolteanu.ca`) + Cloudflare Mesh WARP Connector (`10.0.10.10`)
  - `hosts/o11y.nix`: VictoriaMetrics, VictoriaLogs, Grafana (`10.0.10.20` / `https://grafana.lab.paulolteanu.ca`)
  - `hosts/builder.nix`: `x86_64-linux` Nix remote builder + Harmonia binary cache (`10.0.10.30` / `https://cache.lab.paulolteanu.ca`)
  - `hosts/apps.nix`: Homelab apps VM — Homepage dashboard (`10.0.10.40` / `https://lab.paulolteanu.ca`)
  - `secrets/edge.yaml`: SOPS-encrypted runtime secrets for `edge`
  - `secrets/builder.yaml`: SOPS-encrypted Harmonia binary cache signing key for `builder`
  - `secrets/host-keys/`: SOPS-encrypted SSH host keys injected during `nixos-anywhere` bootstrap
  - `dashboards/proxmox-ve.json`: Provisioned Proxmox VE & PBS Grafana dashboard
- `tofu/`: OpenTofu configuration (remote AES-GCM encrypted state on Cloudflare R2)
  - `providers.tf`, `variables.tf`: Backend, AES-GCM state encryption, providers, and shared locals
  - `proxmox.tf`: Pinned + SHA512-verified Debian 13 `genericcloud` image on both nodes and PVE InfluxDB metric server (`o11y`)
  - `pbs.tf`: Cross-node Proxmox Backup Server 4 VMs (`pbs-1`, `pbs-2`), client-side encrypted PBS storage, and nightly backup jobs
  - `cloudflare.tf`: Cloudflare DNS (`*.lab.paulolteanu.ca` + per-VM `A` records), WARP Connector (`homelab-edge`), `10.0.10.0/24` route, and WARP Split Tunnel
  - `modules/debian-vm/`: Reusable Debian 13 VM module (cloud-init, DHCP/static IP, VLAN-ready)
  - `modules/nixos-vm/`: Hands-off NixOS VM module (`nixos-anywhere` + `disko`)
  - `vms.tf`, `vms/`: Workload VMs (`o11y.tf`, `edge.tf`, `builder.tf`, `apps.tf`)
  - `outputs.tf`: VM IPs, sensitive PBS encryption keys, and WARP Connector token
- `ansible/`: Proxmox VE & PBS host configuration (`site.yml` importing `pve.yml`, `pbs.yml`, and `common.yml` — SSH keys & hardening, APT repos, PBS install/datastore/jobs/users/metrics, `node_exporter`, and `systemd-journal-upload`)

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
- `nixos/secrets/host-keys/<host>.yaml`: SSH host keys encrypted to `&admin` so `nixos-anywhere` can inject them on first boot

## Adding a New NixOS VM & Managing Secrets

1. **Add the host to `hosts.json`** under `vms` (`node`, `vm_id`, `vlan`, `ip`, `gateway`). `flake.nix`, `deploy-rs`, Cloudflare DNS, `o11y` `node_exporter` scrape targets, and `just ssh` all pick it up automatically.
2. **Pre-generate its persisted SSH host key**:
   ```bash
   just sops-gen-host-key <name>
   ```
   This encrypts the VM's SSH host keypair to `nixos/secrets/host-keys/<name>.yaml` (required by `modules/nixos-vm` so host identities survive full rebuilds), records its public key in `ssh_known_hosts`, and registers `&<name>` + its `nixos/secrets/<name>.yaml` rule in `.sops.yaml`.
3. **Create `nixos/hosts/<name>.nix`** with `networking.hostName = "<name>";`. To expose a web UI through Traefik on `edge` (and optionally add a card to Homepage on `apps`), declare `homelab.proxy`:
   ```nix
   homelab.proxy.<subdomain> = {
     port = 8080;
     homepage = {
       name = "My Service";
       description = "Short description";
       icon = "my-service.svg"; # optional; category defaults to "Services"
     };
   };
   ```
4. **(Optional — if the VM needs runtime SOPS secrets)**:
   - Create/edit the encrypted secrets file and reference it in `nixos/hosts/<name>.nix`:
     ```bash
     just sops-edit <name>
     ```
     ```nix
     sops = {
       defaultSopsFile = ../secrets/<name>.yaml;
       secrets.my_secret = {};
     };
     ```
   - **Updating secrets later**: run `just sops-edit <host>` to add/rotate values, then `just nixos-deploy .#<host>`. If you ever change recipients in `.sops.yaml`, re-key existing files with `sops updatekeys nixos/secrets/<host>.yaml`.
5. **Add the OpenTofu VM definition in `tofu/vms/<name>.tf`** calling `../modules/nixos-vm` (set `build_on_remote = false` once `builder` is configured on your workstation), and optionally add outputs in `tofu/vms/outputs.tf` and `tofu/outputs.tf`.
6. **Provision and roll out**:
   ```bash
   jj status          # snapshot new files so Nix flakes can see them
   just nixos-check   # verify all NixOS configs evaluate cleanly
   just tofu-init     # register the new module.<name> block
   just tofu-apply    # create DNS + VM and install NixOS (injecting host-keys/<name>.yaml)
   just nixos-deploy  # update o11y scrape targets, edge Traefik routes, and apps Homepage cards
   ```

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
just nixos-deploy              # or: just nixos-deploy .#edge / .#o11y / .#builder / .#apps
just ansible-check             # supports extra args e.g. --limit pbs or --limit titan1
just ansible-apply             # or: bws run -- just ansible-apply (to bootstrap/rotate PBS passwords)
just ssh o11y                  # also works for edge, builder, apps, titan1, titan2, pbs-1, pbs-2
```
