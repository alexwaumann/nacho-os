import * as Updates from "expo-updates";
import type { CurrentlyRunningInfo } from "expo-updates";

/**
 * Over-the-air JS updates (EAS Update) run only in Release builds. Development builds load the JS
 * from Metro and leave all of this alone.
 */
export const isUpdatesActive = !__DEV__ && Updates.isEnabled;

/** Coming back to the app checks again at most this often */
const FOREGROUND_CHECK_INTERVAL_MS = 30 * 60 * 1000;

/** A download that finishes this soon after "Check for updates" was tapped is that check's */
const MANUAL_CHECK_WINDOW_MS = 60 * 1000;

// expo-updates already checks on every cold start (`checkAutomatically: ON_LOAD` in app.json),
// so the launch counts as a check
let lastCheckAt = Date.now();
let lastManualCheckAt = 0;
let inFlight: Promise<UpdateCheckOutcome> | null = null;

export type UpdateCheckOutcome = "downloaded" | "upToDate";

export function isForegroundCheckDue(now = Date.now()) {
  return now - lastCheckAt >= FOREGROUND_CHECK_INTERVAL_MS;
}

/** True right after "Check for updates": Account shows the result, so no toast is needed. */
export function isManualCheckRecent(now = Date.now()) {
  return now - lastManualCheckAt < MANUAL_CHECK_WINDOW_MS;
}

/**
 * Asks EAS Update for a newer update for this build and downloads it. The download is used on
 * the next launch, or right away with `restartWithUpdate()`. Only one check runs at a time.
 */
export function checkAndDownloadUpdate({ isManual = false } = {}): Promise<UpdateCheckOutcome> {
  if (isManual) lastManualCheckAt = Date.now();
  inFlight ??= (async () => {
    lastCheckAt = Date.now();
    try {
      const check = await Updates.checkForUpdateAsync();
      if (!check.isAvailable) return "upToDate";
      await Updates.fetchUpdateAsync();
      return "downloaded";
    } finally {
      inFlight = null;
    }
  })();
  return inFlight;
}

/** Restarts the JS with the downloaded update (a second or two of splash screen). */
export function restartWithUpdate() {
  return Updates.reloadAsync();
}

/** "Update: Nov 28, 3:05 PM (1a2b3c4d)", or "Update: none yet" while running the installed JS. */
export function describeRunningUpdate({
  isEmbeddedLaunch,
  updateId,
  createdAt,
}: CurrentlyRunningInfo) {
  if (isEmbeddedLaunch || !updateId) return "Update: none yet";
  const shortId = updateId.slice(0, 8);
  if (!createdAt) return `Update: ${shortId}`;
  const date = createdAt.toLocaleString("en-US", {
    month: "short",
    day: "numeric",
    hour: "numeric",
    minute: "2-digit",
  });
  return `Update: ${date} (${shortId})`;
}
