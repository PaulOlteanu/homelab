#!/usr/bin/env bash
set -euo pipefail

: "${WARP_TOKEN_FILE:?WARP_TOKEN_FILE is required}"

ready=0
for _ in $(seq 1 30); do
  if warp-cli --accept-tos status >/dev/null 2>&1; then
    ready=1
    break
  fi
  sleep 1
done

if [[ "$ready" -ne 1 ]]; then
  echo "Timed out waiting for warp-svc to become ready" >&2
  exit 1
fi

if ! warp-cli --accept-tos registration show >/dev/null 2>&1; then
  token="$(cat "$WARP_TOKEN_FILE")"
  warp-cli --accept-tos connector new "$token"
fi

warp-cli --accept-tos connect
