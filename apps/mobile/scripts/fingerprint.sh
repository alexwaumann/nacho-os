#!/usr/bin/env bash
# Prints this checkout's runtime version: the fingerprint of the native app (README: Updates).
# Run from apps/mobile: bun run fingerprint
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

./node_modules/.bin/expo-updates runtimeversion:resolve --platform ios 2>/dev/null |
  node -e 'let s = ""; process.stdin.on("data", (d) => (s += d)).on("end", () => console.log(JSON.parse(s).runtimeVersion));'
