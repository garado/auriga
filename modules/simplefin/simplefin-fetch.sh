#!/usr/bin/env bash

# Manual entry point for simplefin-fetch script

set -euo pipefail

: "${SIMPLEFIN_PROPS:?}" "${SIMPLEFIN_BIN:?}"

props=()
while IFS= read -r prop; do
  props+=(-p "$prop")
done <<<"$SIMPLEFIN_PROPS"

exec sudo systemd-run --quiet --collect --pipe --wait \
  --unit="simplefin-fetch-manual-$$" \
  "${props[@]}" \
  "$SIMPLEFIN_BIN" "$@"
