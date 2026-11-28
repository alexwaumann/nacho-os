import { useUpdates } from "expo-updates";
import { useState } from "react";
import { StyleSheet, View } from "react-native";

import { Button } from "@/components/ui/button";
import { Text } from "@/components/ui/text";
import { toastError } from "@/components/ui/toast";
import { space } from "@/lib/theme";

import {
  checkAndDownloadUpdate,
  describeRunningUpdate,
  isUpdatesActive,
  restartWithUpdate,
} from "../lib/appUpdates";

type CheckState = "idle" | "checking" | "upToDate" | "failed";

/**
 * Account's footer, under "Nacho OS 1.0.0": which update is running, and "Check for updates"
 * with a plain answer. Hidden in development builds (no updates there).
 */
export function AppUpdateStatus() {
  const { currentlyRunning, isUpdatePending, isRestarting } = useUpdates();
  const [checkState, setCheckState] = useState<CheckState>("idle");

  const handleCheck = async () => {
    setCheckState("checking");
    try {
      const outcome = await checkAndDownloadUpdate({ isManual: true });
      // A download shows up as `isUpdatePending`
      setCheckState(outcome === "upToDate" ? "upToDate" : "idle");
    } catch (error) {
      console.log("Update check failed:", error);
      setCheckState("failed");
    }
  };

  const handleRestart = () => {
    restartWithUpdate().catch((error: unknown) => toastError("Couldn't restart", error));
  };

  if (!isUpdatesActive) return null;

  return (
    <View style={styles.container}>
      <Text variant="footnote" tone="muted" style={styles.centered}>
        {describeRunningUpdate(currentlyRunning)}
      </Text>
      {isUpdatePending ?
        <>
          <Text variant="caption" style={styles.centered} accessibilityLiveRegion="polite">
            Update downloaded. Restart the app to use it.
          </Text>
          <Button title="Restart" isLoading={isRestarting} onPress={handleRestart} />
        </>
      : <>
          <Button
            title="Check for updates"
            variant="ghost"
            isLoading={checkState === "checking"}
            onPress={handleCheck}
          />
          {checkState === "upToDate" ?
            <Text variant="caption" tone="muted" style={styles.centered}>
              You&apos;re up to date.
            </Text>
          : checkState === "failed" ?
            <Text variant="caption" tone="destructive" style={styles.centered}>
              Couldn&apos;t check for updates. Check your connection and try again.
            </Text>
          : null}
        </>
      }
    </View>
  );
}

const styles = StyleSheet.create({
  container: { gap: space.sm },
  centered: { textAlign: "center" },
});
