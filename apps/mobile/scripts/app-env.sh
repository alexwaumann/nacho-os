#!/usr/bin/env bash
# The EXPO_PUBLIC_* values a bundle is built with, per Convex deployment (README: Setup):
#
#   development  apps/mobile/.env.local              Metro, Debug builds, `preview` updates
#   production   apps/mobile/.env.production.local   Release builds, TestFlight, `production` updates
#
# Expo reads the same files on its own (in production mode `.env.production.local` wins over
# `.env.local`); the scripts export them too, so a build or update can't silently fall back to the
# other deployment.
#
#   ./scripts/app-env.sh production     check the values (prints the Convex URL, never the key)
#   source scripts/app-env.sh && export_app_env production    export them (from a script)

APP_ENV_NAMES=(EXPO_PUBLIC_CLERK_PUBLISHABLE_KEY EXPO_PUBLIC_CONVEX_URL)

# The last NAME=value in a file, without surrounding quotes
read_env_value() {
  local file="$1" name="$2" value
  value="$(grep -E "^${name}=" "$file" 2>/dev/null | tail -n 1 | cut -d= -f2- || true)"
  value="${value%$'\r'}"
  value="${value%\"}"
  value="${value#\"}"
  printf '%s' "$value"
}

export_app_env() {
  local mode="$1" file name value dev_url
  case "$mode" in
    development) file=".env.local" ;;
    production) file=".env.production.local" ;;
    *)
      echo "export_app_env: mode must be development or production, not \"$mode\"" >&2
      return 2
      ;;
  esac

  for name in "${APP_ENV_NAMES[@]}"; do
    value="$(read_env_value "$file" "$name")"
    if [[ -z "$value" ]]; then
      echo "${name} is missing from apps/mobile/${file} (README: Setup)." >&2
      return 1
    fi
    export "${name}=${value}"
  done

  if [[ "$EXPO_PUBLIC_CONVEX_URL" != https://*.convex.cloud ]]; then
    echo "EXPO_PUBLIC_CONVEX_URL in apps/mobile/${file} is \"$EXPO_PUBLIC_CONVEX_URL\"," >&2
    echo "not a https://<deployment>.convex.cloud address." >&2
    return 1
  fi

  if [[ "$mode" == production ]]; then
    dev_url="$(read_env_value .env.local EXPO_PUBLIC_CONVEX_URL)"
    if [[ "$EXPO_PUBLIC_CONVEX_URL" == "$dev_url" ]]; then
      echo "apps/mobile/.env.production.local points at the dev deployment ($dev_url)." >&2
      echo "Set EXPO_PUBLIC_CONVEX_URL there to the production deployment (README: Setup)." >&2
      return 1
    fi
  fi
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  set -euo pipefail
  cd "$(dirname "${BASH_SOURCE[0]}")/.."
  export_app_env "${1:-}"
  echo "${1} build: Convex ${EXPO_PUBLIC_CONVEX_URL}"
fi
