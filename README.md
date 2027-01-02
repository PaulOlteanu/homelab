# Homelab

Proxmox VE cluster managed with OpenTofu, NixOS (`disko` + `deploy-rs` + `sops-nix`), Ansible, and Bitwarden Secrets Manager (`bws`).

## Architecture
- **Infrastructure (`tofu/`)**: Provisions Debian/NixOS VMs, Proxmox Backup Server (PBS) nodes, encrypted PBS backups, internal DNS, and Cloudflare Mesh (WARP Connector) using AES-GCM encrypted remote state on Cloudflare R2.
- **NixOS VMs (`nixos/`)**: Declarative VM configs sharing a common baseline (`zramSwap`, SSH, `sops-nix`, `node_exporter` + `vector`, Harmonia binary cache). Services declare `homelab.proxy` entries that automatically wire up Traefik reverse-proxy routes (wildcard Let's Encrypt TLS via DNS-01) and Homepage cards.
- **Deployments (`.github/workflows/deploy.yml`)**: Pushing NixOS changes to `main` triggers a self-hosted GitHub Actions runner on `builder`, which runs `nix flake check` and `deploy-rs` (with `magicRollback`) across all VMs, deploying `builder` last. Manual full or single-host deploys can also be triggered via `workflow_dispatch`.
- **Host Config (`ansible/`)**: Configures Proxmox VE and PBS hosts (SSH hardening, APT repos, PBS datastores/jobs, `node_exporter`, and `vector`).

## Layout
- `flake.nix`: Root Nix flake (NixOS VM configs, `deploy-rs`, `nixos-anywhere`, `sops-nix`, and pinned `devShell`)
- `hosts.json`: Single source of truth for host IPs, VM IDs, VLANs, and domain (shared by OpenTofu, NixOS, Ansible, and `just`)
- `ssh-keys.json` / `ssh_known_hosts`: Shared SSH public keys and tracked host keys
- `.sops.yaml`: SOPS `age` encryption rules for NixOS secrets
- `scripts/`: Helper scripts (`ssh.sh`, `sops-gen-host-key.sh`, `nixos-install.sh`)
- `nixos/`:
  - `common.nix`, `disko.nix`: Shared VM baseline and disk layout
  - `modules/`: Cross-host NixOS modules (`monitoring-agent/`, `proxy.nix`)
  - `services/`: Per-service modules (`traefik.nix`, `warp-connector/`, `victoriametrics.nix`, `victorialogs.nix`, `grafana/`, `homepage.nix`, `harmonia.nix`, `github-runner.nix`)
  - `hosts/`: Thin per-VM manifests composing `services/`
  - `secrets/`: SOPS-encrypted runtime secrets and bootstrap SSH host keys
- `tofu/`: OpenTofu root config, reusable `debian-vm` / `nixos-vm` modules, and per-VM definitions under `tofu/vms/`
- `ansible/`: Proxmox VE & PBS playbooks (`site.yml`, `pve.yml`, `pbs.yml`, `common.yml`)

## Adding a New NixOS VM

1. **Add the host to `hosts.json`** under `vms` (`node`, `vm_id`, `vlan`, `ip`, `gateway`). `flake.nix`, `deploy-rs`, Cloudflare DNS, scrape targets, and `just ssh` pick it up automatically.
2. **Pre-generate its persisted SSH host key**:
   ```bash
   just sops-gen-host-key <name>
   ```
   Encrypts the host keypair to `nixos/secrets/host-keys/<name>.yaml`, adds the public key to `ssh_known_hosts`, and registers the host in `.sops.yaml`.
3. **Create `nixos/hosts/<name>.nix`** with `networking.hostName = "<name>";`. To expose a web UI through Traefik (and optionally add a Homepage card), declare `homelab.proxy`:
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
4. **(Optional) Add runtime SOPS secrets**:
   ```bash
   just sops-edit <name>
   ```
   Then reference `sops.defaultSopsFile = ../secrets/<name>.yaml;` and `sops.secrets.<key> = {};` in `nixos/hosts/<name>.nix`.
5. **Add the OpenTofu VM definition in `tofu/vms/<name>.tf`** calling `../modules/nixos-vm` (set `build_on_remote = true` if provisioning from macOS).
6. **Provision and roll out**:
   ```bash
   jj status          # snapshot new files so Nix flakes can see them
   just check         # verify NixOS configs evaluate cleanly and lint shell scripts
   just tofu-init     # register the new module.<name> block
   just tofu-apply    # create DNS + VM and install NixOS
   jj git push        # GitHub Actions runner on builder deploys all VMs
   ```

## Managing Secrets
- **OpenTofu / Ansible secrets** are injected at runtime via Bitwarden Secrets Manager (`bws run --`, requires `BWS_ACCESS_TOKEN`).
- **NixOS runtime secrets** are encrypted with SOPS (`age`) under `nixos/secrets/`:
  - Edit or rotate a host's secrets with `just sops-edit <host>`, then push to `main` to deploy.
  - After changing recipients in `.sops.yaml`, re-key existing files with `sops updatekeys nixos/secrets/<host>.yaml`.

## Common Commands
Run `just` to list all recipes (or `just dev` for the pinned Nix devShell):
```bash
just check                     # nix flake check + shellcheck
just fmt                       # format Nix, OpenTofu, and shell files
just tofu-plan
just tofu-apply
just tofu-output
just ansible-check             # supports extra args e.g. --limit pbs or --limit titan1
just ansible-apply             # or: bws run -- just ansible-apply
just ssh <host>                # works for any NixOS VM, PVE, or PBS host
```
