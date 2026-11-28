import { useUpdates } from "expo-updates";
import { useEffect, useRef } from "react";
import { AppState } from "react-native";

import { toast, toastError } from "@/components/ui/toast";

import {
  checkAndDownloadUpdate,
  isForegroundCheckDue,
  isManualCheckRecent,
  isUpdatesActive,
  restartWithUpdate,
} from "../lib/appUpdates";

const UPDATE_TOAST_ID = "app-update";
const UPDATE_TOAST_MS = 15_000;

/**
 * Keeps the app up to date without getting in the way (root layout, Release builds only):
 * expo-updates checks on launch, this checks again when the app comes back to the foreground
 * (at most every 30 minutes), downloads quietly, and then offers "Restart" in a toast. Ignoring
 * it is fine: the update is used the next time the app opens.
 */
export function useUpdatePrompt() {
  const { isUpdatePending, downloadedUpdate } = useUpdates();
  const promptedUpdateId = useRef<string | null>(null);

  useEffect(() => {
    if (!isUpdatesActive) return;
    const subscription = AppState.addEventListener("change", (state) => {
      if (state !== "active" || !isForegroundCheckDue()) return;
      checkAndDownloadUpdate().catch((error: unknown) => {
        // Weak signal is normal; the next launch or foreground tries again
        console.log("Update check failed:", error);
      });
    });
    return () => subscription.remove();
  }, []);

  useEffect(() => {
    if (!isUpdatesActive || !isUpdatePending) return;
    const updateId = downloadedUpdate?.updateId ?? "rollback";
    if (promptedUpdateId.current === updateId) return;
    promptedUpdateId.current = updateId;
    // "Check for updates" in Account shows its own Restart button
    if (isManualCheckRecent()) return;

    toast.info("An update is ready", {
      id: UPDATE_TOAST_ID,
      description: "Restart to use it now, or it's used next time you open the app.",
      duration: UPDATE_TOAST_MS,
      action: {
        label: "Restart",
        onPress: () => {
          restartWithUpdate().catch((error: unknown) => toastError("Couldn't restart", error));
        },
      },
    });
  }, [isUpdatePending, downloadedUpdate]);
}
