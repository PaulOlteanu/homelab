#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 1 ]]; then
  echo "Usage: $0 <vm-name>" >&2
  exit 1
fi

host="$1"
repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_root"

run_in_devshell_if_missing() {
  local bin="$1"
  shift
  if command -v "$bin" >/dev/null 2>&1; then
    "$bin" "$@"
  else
    nix develop -c "$bin" "$@"
  fi
}

if ! ip=$(jq -er --arg h "$host" '.vms[$h].ip' hosts.json 2>/dev/null); then
  echo "Add '$host' to hosts.json under .vms first" >&2
  exit 1
fi
domain=$(jq -er '.domain' hosts.json)

out="nixos/secrets/host-keys/${host}.yaml"
if [[ -f "$out" ]]; then
  echo "Refusing to overwrite existing $out (delete it first to rotate)" >&2
  exit 1
fi
mkdir -p "$(dirname "$out")"

umask 077
tmpdir=$(mktemp -d)
trap 'rm -rf "$tmpdir"' EXIT

ssh-keygen -q -t ed25519 -N "" -C "root@${host}" -f "$tmpdir/ssh_host_ed25519_key"
jq -n \
  --rawfile k "$tmpdir/ssh_host_ed25519_key" \
  --rawfile p "$tmpdir/ssh_host_ed25519_key.pub" \
  '{ssh_host_ed25519_key: $k, ssh_host_ed25519_key_pub: $p}' >"$tmpdir/in.json"

run_in_devshell_if_missing sops \
  --input-type json \
  --output-type yaml \
  --filename-override "$out" \
  -e "$tmpdir/in.json" >"${out}.tmp"
chmod 0644 "${out}.tmp"
mv "${out}.tmp" "$out"

pub_entry=$(awk '{print $1, $2}' "$tmpdir/ssh_host_ed25519_key.pub")
if [[ -f ssh_known_hosts ]]; then
  grep -vE "^(${ip//./\\.}|[^ ]*,${host}\.${domain//./\\.}) " ssh_known_hosts >"$tmpdir/known_hosts" || true
else
  : >"$tmpdir/known_hosts"
fi
echo "${ip},${host}.${domain} ${pub_entry}" >>"$tmpdir/known_hosts"
install -m 0644 "$tmpdir/known_hosts" ssh_known_hosts

age_key=$(run_in_devshell_if_missing ssh-to-age -i "$tmpdir/ssh_host_ed25519_key.pub")
rule_regex="nixos/secrets/${host}\\.yaml$"

HOST="$host" AGE_KEY="$age_key" RULE_REGEX="$rule_regex" \
  run_in_devshell_if_missing yq -i '
    with(select(.keys | map(anchor) | contains([strenv(HOST)]) | not);
      .keys += [(strenv(AGE_KEY) | . anchor = strenv(HOST))]
    ) |
    (.keys[] | select(anchor == strenv(HOST))) = strenv(AGE_KEY) |
    with(select(.creation_rules | map(.path_regex) | contains([strenv(RULE_REGEX)]) | not);
      .creation_rules += [{
        "path_regex": strenv(RULE_REGEX),
        "key_groups": [{"age": [("" | . alias = "admin"), ("" | . alias = strenv(HOST))]}]
      }]
    )
  ' .sops.yaml

echo "Saved encrypted host key to $out, updated ssh_known_hosts, and registered &${host} (${age_key}) in .sops.yaml"
