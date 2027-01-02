#!/usr/bin/env bash
set -euo pipefail

: "${VM_NAME:?VM_NAME is required}"
: "${TARGET_IP:?Could not determine target IP}"
: "${FLAKE_REF:?FLAKE_REF is required}"
: "${BUILD_ON_REMOTE:=false}"

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
host_key_file="${repo_root}/nixos/secrets/host-keys/${VM_NAME}.yaml"

if [[ ! -f "$host_key_file" ]]; then
  echo "ERROR: Missing $host_key_file — run 'just sops-gen-host-key ${VM_NAME}' first" >&2
  exit 1
fi

tmpdir="$(mktemp -d)"
trap 'rm -rf "$tmpdir"' EXIT
install -d -m 0755 "$tmpdir/etc/ssh"

host_keys_json="$(sops -d --output-type json "$host_key_file")"

umask 077
printf '%s' "$host_keys_json" | jq -je '(.ssh_host_ed25519_key | sub("\n+$"; "")) + "\n"' >"$tmpdir/etc/ssh/ssh_host_ed25519_key"
chmod 0600 "$tmpdir/etc/ssh/ssh_host_ed25519_key"
printf '%s' "$host_keys_json" | jq -je '(.ssh_host_ed25519_key_pub | sub("\n+$"; "")) + "\n"' >"$tmpdir/etc/ssh/ssh_host_ed25519_key.pub"
chmod 0644 "$tmpdir/etc/ssh/ssh_host_ed25519_key.pub"

ready=0
for _ in $(seq 1 30); do
  if ssh -o BatchMode=yes -o ConnectTimeout=2 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null "root@${TARGET_IP}" true 2>/dev/null; then
    ready=1
    break
  fi
  sleep 2
done

if [[ "$ready" -ne 1 ]]; then
  echo "ERROR: Timed out waiting for SSH on root@${TARGET_IP}" >&2
  exit 1
fi

# On non-x86_64-linux workstations (e.g. macOS), run nixos-anywhere on builder
# so tiny target VMs don't have to evaluate/build NixOS themselves.
if [[ "$BUILD_ON_REMOTE" != "true" && "$(uname -s)-$(uname -m)" != "Linux-x86_64" ]]; then
  builder_ip="$(jq -er '.vms.builder.ip' "${repo_root}/hosts.json")"
  ssh_opts=(-A -o "UserKnownHostsFile=${repo_root}/ssh_known_hosts" -o UpdateHostKeys=no)

  remote_tmp="$(ssh "${ssh_opts[@]}" "admin@${builder_ip}" 'mktemp -d')"
  # shellcheck disable=SC2329
  cleanup() {
    rm -rf "$tmpdir"
    # shellcheck disable=SC2029
    ssh "${ssh_opts[@]}" "admin@${builder_ip}" "rm -rf '${remote_tmp}'" >/dev/null 2>&1 || true
  }
  trap cleanup EXIT

  # shellcheck disable=SC2029
  tar -C "$repo_root" -cf - flake.nix flake.lock hosts.json ssh-keys.json ssh_known_hosts nixos |
    ssh "${ssh_opts[@]}" "admin@${builder_ip}" "mkdir -p '${remote_tmp}/repo' && tar -C '${remote_tmp}/repo' -xf -"
  # shellcheck disable=SC2029
  tar -C "$tmpdir" -cf - etc |
    ssh "${ssh_opts[@]}" "admin@${builder_ip}" "mkdir -p '${remote_tmp}/extra-files' && tar -C '${remote_tmp}/extra-files' -xf -"

  # shellcheck disable=SC2029
  ssh "${ssh_opts[@]}" "admin@${builder_ip}" \
    "nix run 'path:${remote_tmp}/repo#nixos-anywhere' -- --flake 'path:${remote_tmp}/repo#${VM_NAME}' --extra-files '${remote_tmp}/extra-files' --target-host 'root@${TARGET_IP}'"
  exit 0
fi

args=(
  --flake "$FLAKE_REF"
  --extra-files "$tmpdir"
  --target-host "root@${TARGET_IP}"
)
if [[ "$BUILD_ON_REMOTE" == "true" ]]; then
  args+=(--build-on remote)
fi

nix run "${repo_root}#nixos-anywhere" -- "${args[@]}"
