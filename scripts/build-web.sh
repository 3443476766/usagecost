#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 3443476766
# Build the MoonBit wasm-gc bridge and copy the release artifact next to the static demo.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

moon build --target wasm-gc --release

RAW="_build/wasm-gc/release/build/cmd/web/web.wasm"
if [ ! -f "$RAW" ]; then
  echo "error: expected wasm artifact not found: $RAW" >&2
  exit 1
fi

if [ ! -s "$RAW" ]; then
  echo "error: wasm artifact is empty: $RAW" >&2
  exit 1
fi

cp "$RAW" web/usagecost.wasm
printf 'web/usagecost.wasm: %s bytes\n' "$(wc -c < web/usagecost.wasm | tr -d ' ')"
