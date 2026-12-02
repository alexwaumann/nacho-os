#!/usr/bin/env bash
# Publishes the current JS to EAS Update. Run from apps/mobile through the package.json scripts:
#   bun run update "Fix the Jobs search"           -> channel "production" (the phones)
#   bun run update:preview "Try the new Today card" -> channel "preview" (test builds)
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

channel="${1:-}"
shift || true
message="${*:-}"

if [[ -z "$message" ]]; then
  echo "Say what changed: bun run update \"Fix the Jobs search\"" >&2
  exit 1
fi

# The bundle needs EXPO_PUBLIC_* (the app can't start without them), and each channel talks to its
# own Convex deployment: production -> .env.production.local (prod), preview -> .env.local (dev).
# eas update turns off .env files when given --environment (there are no EAS environment
# variables), but it passes its own environment on to the bundler, so export them here.
# shellcheck source=scripts/app-env.sh
source ./scripts/app-env.sh
case "$channel" in
  production) export_app_env production ;;
  preview) export_app_env development ;;
  *)
    echo "Unknown channel \"$channel\" (production or preview)." >&2
    exit 1
    ;;
esac
echo "Channel ${channel}: Convex ${EXPO_PUBLIC_CONVEX_URL}"

# An update only reaches builds with the same runtime version (fingerprint of the native app)
runtime="$(./scripts/fingerprint.sh)"
last_runtime="$(
  eas update:list --branch "$channel" --platform ios --limit 1 --json --non-interactive \
    2>/dev/null |
    node -e 'let s = ""; process.stdin.on("data", (d) => (s += d)).on("end", () => {
      try { console.log(JSON.parse(s).currentPage?.[0]?.runtimeVersion ?? ""); } catch { console.log(""); }
    });'
)"
echo "Runtime version (fingerprint): ${runtime}"
if [[ -n "$last_runtime" && "$last_runtime" != "$runtime" ]]; then
  echo "Heads-up: the last ${channel} update was for runtime ${last_runtime}." >&2
  echo "The native app changed, so phones only get this update with a new build (bun run testflight)." >&2
fi

exec eas update --channel "$channel" --environment "$channel" --platform ios \
  --message "$message" --non-interactive
