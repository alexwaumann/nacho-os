#!/usr/bin/env bash
# Publishes the current JS to EAS Update. Run from apps/mobile through the package.json scripts:
#   bun run update "Fix the Jobs search"           -> channel "production" (the phones)
#   bun run update:preview "Try the new Today card" -> channel "preview" (test builds)
set -euo pipefail

channel="$1"
shift
message="${*:-}"

if [[ -z "$message" ]]; then
  echo "Say what changed: bun run update \"Fix the Jobs search\"" >&2
  exit 1
fi

# The bundle gets EXPO_PUBLIC_* from .env.local (no EAS environment variables are set up), and the
# app can't start without them
for name in EXPO_PUBLIC_CLERK_PUBLISHABLE_KEY EXPO_PUBLIC_CONVEX_URL; do
  if ! grep -q "^${name}=." .env.local 2>/dev/null; then
    echo "${name} is missing from apps/mobile/.env.local (see README: Setup)." >&2
    exit 1
  fi
done

exec eas update --channel "$channel" --environment "$channel" --platform ios \
  --message "$message" --non-interactive
