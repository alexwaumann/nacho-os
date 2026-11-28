// What decides the EAS Update runtime version (`runtimeVersion.policy: "fingerprint"` in
// app.json): a hash of everything that ends up in the native app. An update only reaches builds
// with the same fingerprint. These are Expo's default ("balanced") skips plus two that never
// change the native app here, so editing them doesn't force a reinstall:
// - package.json `scripts` (only the Bun commands in this folder)
// - `.gitignore`
/** @type {import('expo/fingerprint').Config} */
const config = {
  sourceSkips: [
    // Expo's "balanced" preset
    "PackageJsonAndroidAndIosScriptsIfNotContainRun",
    "ExpoConfigVersions",
    "ExpoConfigRuntimeVersionIfString",
    "EasJson",
    "Easignore",
    "AutolinkingConfigPaths",
    // Ours
    "PackageJsonScriptsAll",
    "GitIgnore",
  ],
};

module.exports = config;
