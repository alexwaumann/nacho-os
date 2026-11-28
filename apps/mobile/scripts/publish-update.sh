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

# The bundle needs EXPO_PUBLIC_* from .env.local (the app can't start without them). eas update
# turns off .env files when given --environment (there are no EAS environment variables), but it
# passes its own environment on to the bundler, so export them here.
for name in EXPO_PUBLIC_CLERK_PUBLISHABLE_KEY EXPO_PUBLIC_CONVEX_URL; do
  value="$(grep -E "^${name}=" .env.local 2>/dev/null | tail -n 1 | cut -d= -f2- || true)"
  if [[ -z "$value" ]]; then
    echo "${name} is missing from apps/mobile/.env.local (see README: Setup)." >&2
    exit 1
  fi
  export "${name}=${value}"
done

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
  echo "The native app changed, so phones only get this update after a reinstall from Xcode." >&2
fi

exec eas update --channel "$channel" --environment "$channel" --platform ios \
  --message "$message" --non-interactive
