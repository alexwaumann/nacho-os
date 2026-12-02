# Nacho OS – iOS app (Expo)

The native iOS rewrite of the web app in the repo root. iOS only, built with
[Expo](https://docs.expo.dev) (SDK 58) and Expo Router, using the same Convex backend and Clerk
sign-in as the website. It installs next to the old Capacitor app: bundle id
`com.complexjty.nachoos` (until December 2026 `com.waumann.nachoos.native`), display name
"Nacho OS". The phones get it from TestFlight (see "Releasing").

It is a **standalone project**: its own `package.json`, `bun.lock` and `node_modules`, not a Bun
workspace with the web app, so its React / React Native versions never clash with the web app's.
Run every command in this README from `apps/mobile`.

## Setup

Needs Xcode (with an iOS Simulator runtime), CocoaPods (`brew install cocoapods`) and Bun.

```bash
bun install                  # in the repo root first: typecheck follows the API types into convex/
cd apps/mobile
bun install
cp .env.example .env.local   # then fill it in (below)
```

The app talks to one of two Convex deployments, picked when the JS is bundled:

| File (git-ignored)      | Convex deployment | Used by                                                            |
| ----------------------- | ----------------- | ------------------------------------------------------------------ |
| `.env.local`            | **dev**           | Metro / Debug builds, `preview` updates                            |
| `.env.production.local` | **production**    | Release builds (TestFlight, `bun run phone`), `production` updates |

Expo loads `.env.production.local` ahead of `.env.local` when it bundles for production (a Release
build or `expo export`), and only `.env.local` for Metro.

The root install is only for `bun run typecheck`: the Convex API types point at the functions in
`convex/`, which import the web app's packages (`@google/genai`, `zod`, …). The app bundle itself
uses only `apps/mobile/node_modules`.

`.env.local` (git-ignored) holds the same values as the web app's `VITE_*` ones in the repo root
`.env.local`:

| Variable                            | Same as                      |
| ----------------------------------- | ---------------------------- |
| `EXPO_PUBLIC_CLERK_PUBLISHABLE_KEY` | `VITE_CLERK_PUBLISHABLE_KEY` |
| `EXPO_PUBLIC_CONVEX_URL`            | `VITE_CONVEX_URL`            |

```bash
grep -E '^VITE_(CLERK_PUBLISHABLE_KEY|CONVEX_URL)=' ../../.env.local | sed 's/^VITE_/EXPO_PUBLIC_/' > .env.local
```

`.env.production.local` has the same Clerk key (there is one Clerk instance, the dev one) and the
**production** Convex URL, `https://resilient-pig-41.convex.cloud` (Convex dashboard → nacho-os →
Production → Settings):

```bash
{ grep '^EXPO_PUBLIC_CLERK_PUBLISHABLE_KEY=' .env.local
  echo 'EXPO_PUBLIC_CONVEX_URL=https://resilient-pig-41.convex.cloud'; } > .env.production.local
./scripts/app-env.sh production   # checks both files; bun run testflight / update do it too
```

`EXPO_PUBLIC_*` values are compiled into the JS bundle; restart Metro after changing them. In
development the app talks to the Convex **dev** deployment (the one the live website uses) and the
Clerk dev instance. Sign in with a username and password. If Clerk asks for more (a code by email or text
for a new device, a second factor, a new password), `src/app/sign-in.tsx` shows that step; which
step comes next is decided by `getSignInStep` in `shared/auth/signInSteps.ts`.

## Run in the Simulator

```bash
bunx expo run:ios                 # prebuild if needed, build, install, start Metro, launch
bunx expo run:ios --device "<simulator name>"   # pick a simulator
```

The app is a **development build** (`expo-dev-client`), not Expo Go: native code is compiled into
the app and the JS comes from Metro. After the first build you only need Metro:

```bash
bun run start                     # = expo start --dev-client (port 8081; add --port 8082 if busy)
```

Rebuild (`bunx expo run:ios`) only when native code changes: a new package with native code, an
`app.json` change (plugins, permissions, icon, splash), or an Expo SDK upgrade. JS/TS changes
reload over Metro.

### Native project (Continuous Native Generation)

`ios/` is **generated** by `expo prebuild` from `app.json` and the config plugins, and is
git-ignored. Never edit it by hand: change `app.json` (or add a config plugin) and regenerate:

```bash
bun run prebuild                  # = expo prebuild --platform ios --clean
```

Building by hand (what the skeleton PR did, to keep build output inside the worktree):

```bash
cd ios && xcodebuild -workspace NachoOS.xcworkspace -scheme NachoOS -configuration Debug \
  -sdk iphonesimulator -destination "id=<simulator udid>" -derivedDataPath build/DerivedData build
xcrun simctl install <simulator udid> build/DerivedData/Build/Products/Debug-iphonesimulator/NachoOS.app
```

Free disk afterwards with `rm -rf ios/build` (and `~/Library/Developer/Xcode/DerivedData/NachoOS-*`
if you built from Xcode or `expo run:ios`).

## Install on a real iPhone with a cable

The phones normally get the app from **TestFlight** (see "Releasing"). A cable install is for
trying a build on your own phone. It's a Release build, so it uses the **production** Convex
deployment (`.env.production.local`) and takes `production` updates. With a free Apple ID instead
of the team's paid membership, the app stops opening after **7 days** and must be reinstalled.

1. Xcode → Settings → Accounts: add your Apple ID (one in team `M3UCJ5LW4G`).
2. `bun run prebuild`, then `xed ios` to open the workspace.
3. Signing comes from `ios.appleTeamId` in `app.json` (the owner's team, `M3UCJ5LW4G`), so
   prebuild sets it and regenerating `ios/` doesn't lose it. Check Target **NachoOS** →
   _Signing & Capabilities_ shows _Automatically manage signing_ with that team. Someone else
   building for their own phone changes the team locally (don't commit that).
4. Connect the iPhone by cable and trust the Mac. On the phone, turn on
   _Settings → Privacy & Security → Developer Mode_ (it restarts).
5. Pick the phone as the run destination. For a build that runs **without Metro**, choose
   _Product → Scheme → Edit Scheme → Run → Build Configuration → Release_; Debug builds need Metro
   running on the same network.
6. Run. The first time, the phone refuses to open it: _Settings → General → VPN & Device
   Management_ → your Apple ID → _Trust_.
7. Every 7 days: connect the phone and press Run again (data in the app is kept).

**Easiest:** with the phone connected, `bun run phone` (checks `.env.production.local`, then
`expo run:ios --device --configuration Release`) builds Release and installs it, no Xcode scheme
editing. If the app opens on an
"Nacho OS · Development Build / Searching for development servers" screen, a Debug build got
installed: `bun run prebuild` resets the Xcode scheme to Debug, so run `bun run phone` (or set the
scheme to Release again) and reinstall.

**After pulling new changes**, before building for the phone:

```bash
bun install                       # at the repo root
cd apps/mobile && bun install     # new native modules land here
bunx expo prebuild --platform ios # apply app.json / native module changes to ios/ (runs pod install)
```

A build error like "Unable to resolve module expo-…" means the `bun install` step was skipped;
a missing feature that needs Info.plist keys (e.g. "Open in Nacho OS") means `ios/` wasn't
regenerated.

A phone build made this way gets JS fixes over the air; see "Updates" next.

## Updates (EAS Update)

JS-only changes reach the phones over the air: no cable, no Mac. Native changes need a new
TestFlight build (see "Releasing"). The EAS project is `@complexjty/nacho-os` on expo.dev
(`owner` and `extra.eas.projectId` in `app.json`), with two channels, each serving the branch of
the same name:

| Channel      | Used by                                                             |
| ------------ | ------------------------------------------------------------------- |
| `production` | the phones (the channel in `app.json`); Convex **production**       |
| `preview`    | Simulator test builds (see "Testing updates" below); Convex **dev** |

**In the app** (Release builds only; development builds use Metro and skip all of this):

- Every launch asks for a newer update in the background and downloads it
  (`checkAutomatically: "ON_LOAD"`). `fallbackToCacheTimeout: 0` means a launch never waits for
  the network: it starts with what's on the phone, which matters on weak cell signal.
- Coming back to the app checks again, at most every 30 minutes.
- When a download finishes, a toast says "An update is ready" with **Restart**. Ignoring it is
  fine: the update is used the next time the app opens from scratch.
- Account, under "Nacho OS 1.0.0": the update in use ("Update: Nov 28 at 3:05 PM (1a2b3c4d)", or
  "none yet" for the JS the app was installed with) and **Check for updates**.

Code: `src/features/updates/` (`useUpdatePrompt` in the root layout, `AppUpdateStatus` in Account).

### Publish after merging to main

```bash
git checkout main && git pull
bun install && cd apps/mobile && bun install
bun run update "Fix the Jobs search"   # = eas update --channel production (iOS only)
```

- Needs the EAS CLI (`npm install -g eas-cli`), logged in (`eas login`) with access to the
  `complexjty` account.
- The bundle gets `EXPO_PUBLIC_CLERK_PUBLISHABLE_KEY` / `EXPO_PUBLIC_CONVEX_URL` from
  `.env.production.local` for `production` and from `.env.local` for `preview` (there are no EAS
  environment variables). With `--environment` (required for this SDK), `eas update` skips `.env`
  files, so the script exports them itself and stops if they're missing, or if the production file
  points at the dev deployment. Running `eas update` by hand would publish a bundle without them,
  and the app can't start with it: use the script.
- It prints the runtime version (fingerprint) it publishes for and warns when the channel's last
  update was for a different one: then the phones won't get it until they install a new
  TestFlight build.
- A bad update: publish a fixed one, or go back with `eas update:rollback` (asks which).
  expo-updates also falls back on its own when an update crashes at launch.

### Which changes need a reinstall

`runtimeVersion` uses the **fingerprint** policy: a hash of everything that ends up in the native
app (computed at build time by the Xcode build, and by `eas update` when publishing). An update
only reaches builds with the same fingerprint, so a JS update can never land on a phone that is
missing the native module it needs; that phone keeps its current JS until it gets a new build
(`bun run testflight`).

- **Counted** (new build): adding, removing or upgrading a package with native code, `app.json`
  (plugins, permissions, Info.plist keys, icon, splash, the updates settings), `patches/`, Expo
  SDK upgrades.
- **Not counted** (over the air): everything under `src/`, `../../convex`, `../../shared`, JS-only
  packages' code, `version` in `app.json`, `package.json` scripts and `.gitignore`
  (`fingerprint.config.js` skips those two).

To check, compare this checkout's fingerprint with the one the phones run (`bun run update` does
this for you; `eas update:list --branch production` shows each update's runtime version):

```bash
bun run fingerprint   # e.g. 9359c23a90d2ee4d83eb13048f4f264aa44ca570
```

A changed fingerprint isn't an error: publishing still works and reaches new builds, but upload a
new TestFlight build too (`bun run testflight`).

### A phone install that receives updates

Every TestFlight build does (`bun run testflight`), and so does a cable install with
`bun run phone`. Debug builds load JS from Metro and never take updates. The channel
(`production`) comes from `app.json`, so a plain prebuild + Release build is all it takes; don't
edit `ios/`. The app starts with the JS it was built with, then takes newer `production` updates
for its fingerprint.

### Testing updates in the Simulator

Use the `preview` channel, never `production`. Make a Release simulator build whose channel is
`preview` by changing it in the generated (git-ignored) `ios/` only. The fingerprint doesn't
include `ios/`, so it still matches `eas update`, and the next prebuild puts `production` back.
A Release build bundles `.env.production.local`, so export the dev values for it (exported values
win over `.env` files) to keep it on the dev deployment like the `preview` updates:

```bash
bun run prebuild
plutil -replace EXUpdatesRequestHeaders.expo-channel-name -string preview ios/NachoOS/Supporting/Expo.plist
source scripts/app-env.sh && export_app_env development   # this shell only
cd ios && xcodebuild -workspace NachoOS.xcworkspace -scheme NachoOS -configuration Release \
  -sdk iphonesimulator -destination "id=<udid>" -derivedDataPath build/DerivedData build
xcrun simctl install <udid> build/DerivedData/Build/Products/Release-iphonesimulator/NachoOS.app
cd .. && bun run update:preview "Test: <what changed>"
```

Then bring the app back to the foreground (after 30 minutes) or tap Account → Check for updates.
Publish a follow-up that undoes any test change, so `preview` doesn't keep it.

## Releasing

The phones run TestFlight builds of `com.complexjty.nachoos` (team `M3UCJ5LW4G`) against the
**production** Convex deployment. Everything else (Metro, the Simulator, `preview` updates and the
live website) uses **dev**. Develop and test on dev; production changes only by the commands
below, after merging to `main`:

```bash
git checkout main && git pull && bun install && (cd apps/mobile && bun install)
```

**Backend changes** (`convex/`), from the repo root, before the app update that needs them:

```bash
bun run deploy:backend    # = convex deploy: pushes convex/ to production (asks first)
```

Installed apps keep running their JS until they take an update, so a deploy must keep working
with the app versions already out there: add optional fields, new functions and optional
arguments; don't rename, remove or tighten anything an older app calls until every phone runs JS
that no longer uses it. The schema must also validate against production's data. New server env
vars go to production with `bunx convex env set --prod NAME` (dev's stay as they are).

**JS-only changes** (`src/`, `../../shared`, JS-only packages), from `apps/mobile`:

```bash
bun run update "Fix the Jobs search"   # production channel, production Convex
```

**Native changes** (anything in "Which changes need a reinstall") **or every ~80 days**:

```bash
bun run testflight        # fresh ios/, Release archive, upload to App Store Connect
```

TestFlight builds expire after **90 days**, so upload a new one before that even when nothing
native changed. The build number is the UTC time (e.g. `202612021530`); the version is `version`
in `app.json`. After Apple processes the build (about 15 minutes), the phones get it from the
TestFlight app (automatic updates on, or tap Update there).

`bun run testflight` signs with the Apple account in Xcode → Settings → Accounts (no API key).
`-- --archive` builds and signs without uploading; `-- --dry-run` does every check and regenerates
`ios/` without contacting Apple. It stops with a plain message when Xcode isn't signed in, the app
is missing in App Store Connect or the build number was used. Archive, log and `ExportOptions.plist`
land in `apps/mobile/build/testflight/` (git-ignored).

**First upload, once:** the app record must exist in App Store Connect (bundle id
`com.complexjty.nachoos`). Then `bun run testflight -- --archive` to check signing, and
`bun run testflight`. In App Store Connect → TestFlight, add the testers (internal testers are
users of the team's App Store Connect account). Export compliance is answered in `app.json`
(`ITSAppUsesNonExemptEncryption: false`).

## Structure and conventions

```
apps/mobile/
  app.json              # Expo config: name, bundle id, icon, splash, plugins
  metro.config.js       # lets the app import ../../convex and ../../shared (see below)
  assets/               # app-only images (splash logo, sign-in logo)
  src/
    app/                # Expo Router routes (file = screen). Keep route files thin.
      _layout.tsx       # providers, splash, signed-in / signed-out guard, root Stack
      sign-in.tsx
      (tabs)/
        _layout.tsx     # native tab bar (Today, Jobs, Account); voice mic slot
        (today)/        # each tab is a folder with its own Stack (no header on its first screen)
          _layout.tsx
          index.tsx     # "/"
        jobs/           # "/jobs"
        account/        # "/account"
      job/[id].tsx      # job detail, a native formSheet over the tabs ("/job/<id>")
    components/
      ui/               # primitives (kebab-case files): text, button, card, screen, text-field,
                        # toast, segmented-control, section, sheet, swipeable-row
      *.tsx             # shared app components (PascalCase), e.g. TabStack
    features/<feature>/ # per-feature code: components/, hooks/, lib/ (e.g. features/today/)
    hooks/              # app-wide hooks (useTheme, useSyncUser)
    integrations/       # providers (Clerk + Convex)
    lib/                # theme tokens, env, small app-only utilities
```

- **Routes** live in `src/app` and should mostly compose feature components. Put a feature's
  components, hooks and helpers under `src/features/<feature>/` (`today`, `jobs`, `job-sheet`,
  `add-job`, `scan`, `voice`, `account` …), not in `src/app`. Getting and uploading pictures and
  files is shared by several features and lives in `src/features/media/` (see App helpers).
- **New tab screens** that push (e.g. a job list filter) go in the tab's folder; add a
  `<Stack.Screen>` to that tab's `_layout.tsx` if it needs options. **Screens shown over the
  tabs** (sheets, modals) go at the root of `src/app` and get a `<Stack.Screen>` inside the
  signed-in `Stack.Protected` in `src/app/_layout.tsx`.
- **Open a job** with `router.push({ pathname: "/job/[id]", params: { id } })` or
  `<Link href={{ pathname: "/job/[id]", params: { id } }} asChild>`.
  There is only ever one job sheet: opening a job while one is up shows it in that sheet and
  closes a viewer above it (`singleJobSheetRouter` on the root Stack), and `tab` switches tabs.
- **Voice** (`src/features/voice/`): the global mic is `<NativeTabs.BottomAccessory>` in
  `src/app/(tabs)/_layout.tsx` (its state lives in the layout: iOS draws the accessory twice), the
  job mic sits in the job sheet's header. See "Testing voice in the Simulator" below.
- **Naming** follows the root AGENTS.md: components PascalCase, hooks `useX`, UI primitives
  kebab-case, `handle*` event handlers, `is*`/`has*` booleans, `@/` imports after relative Convex
  ones.

### Styling and accessibility

The user is in his 60s on an iPhone 15 Pro Max with **Display Zoom set to "Larger Text"**, which
makes the screen 375×812 pt (not 430×932) and everything bigger, at the default text size. So the
app uses **standard iOS sizes** and lets the phone's settings (Display Zoom, and the text size if
he changes it) do the enlarging. Don't make things bigger in the app itself. Test at 375 pt wide
(a Simulator with Display Zoom on) at the default text size and at an accessibility size (AX2).

- `Text` uses Apple's text styles at the default size, with Apple's line heights (`typography`
  in `src/lib/theme.ts`):

  | Variant      | iOS style   | Size / line | Weight   | Use                                       |
  | ------------ | ----------- | ----------- | -------- | ----------------------------------------- |
  | `largeTitle` | Large Title | 34 / 41     | bold     | sign-in, scanned amounts                  |
  | `title`      | Title 1     | 28 / 34     | bold     | sheet titles                              |
  | `title2`     | Title 2     | 22 / 28     | bold     | the job sheet's address                   |
  | `heading`    | Title 3     | 20 / 25     | semibold | card and section headings                 |
  | `label`      | Headline    | 17 / 22     | semibold | buttons, row titles                       |
  | `body`       | Body        | 17 / 22     | regular  | text (the default)                        |
  | `caption`    | Subheadline | 15 / 20     | regular  | the secondary line under a title          |
  | `footnote`   | Footnote    | 13 / 18     | regular  | group headings ("STATUS"), chips, footers |

  `tone`: `default`, `muted`, `primary`, `destructive`, `onPrimary`. Nothing he reads is smaller
  than 13. Don't use React Native's `Text` directly, and don't set `fontSize` by hand.

- **Dynamic Type**: every variant grows with the text size like its iOS style (`maxScale` stops
  it where Apple's style stops at AX5, so titles grow less than body text). Layouts must reflow,
  not truncate: let text wrap, and at the accessibility sizes (`useIsLargeText()`) stack rows
  (buttons under each other, a switch under its label, an icon above its text). Cap text
  (`maxFontSizeMultiplier`) only where a layout truly can't grow: the hourly forecast strip,
  segmented controls, stop-number badges, the calendar grid, the voice card. Icons next to text
  use `useScaledSize(points)` so they grow with it.
- Sizes: tap targets at least 44 pt (`minTapSize`), main buttons 50 pt (`buttonHeight`, used by
  `Button` and the icon buttons), SF Symbols about the size of the text beside them (17–22 pt).
- **Tabs have no header**: Today, Jobs and Account start right under the status bar.
  `TabStack` hides the header on a tab's first screen; render `<StatusBarScrim />` after the
  screen's scroll view so scrolled content fades out behind the clock. Jobs' search is a
  `SearchField` at the top of the list (there's no header for a native search bar). Screens
  pushed inside a tab (e.g. Account → Home address) get a normal small header with Back.
- `Screen` is the scrolling page body; its insets for the status bar and tab bar are automatic.
- `SegmentedControl` (`options`, `value`, `onChange`; an option can have an `icon`, a `count`
  shown after its label like "Photos 2", or a `detail` line) is the one segmented control:
  Jobs filter and view, the job sheet's tabs, Appearance. It is the single place to swap in
  iOS's native one later (e.g. Expo UI's SwiftUI `Picker`).
- Sheets and modals (`sheet.tsx`): `SheetBar` (Cancel · title · Save, for page sheets with a
  keyboard), `SheetTitle` (big title with a Done or Cancel button), `HeaderButton`, and
  `SheetFooter` (buttons pinned above the home indicator). `Section` / `SectionLabel`
  (`section.tsx`) are the small upper-case group headings ("STATUS", "ON TODAY'S ROUTE").
- Colors come from `useTheme()` (follows the system light/dark setting); the palette in
  `src/lib/theme.ts` is the web brand (`src/styles.css`) in hex. Use `StyleSheet.create` + theme
  values; no styling library.
- Prefer native: SF Symbols (`expo-symbols`), native headers, sheets and tab bar, `Alert` for
  confirmations.

### Interactions

The app should feel like an iOS app: swipe a row to act on it, touch and hold for a menu, a haptic
when something happens. Reuse these patterns on new screens:

- **Swipe actions:** wrap a row (usually a `Card`) in `SwipeableRow` from
  `@/components/ui/swipeable-row`. `leftAction` is revealed by swiping right (the "do it" action,
  e.g. Add to today), `rightAction` by swiping left (Done, Remove, Delete). Each has an SF Symbol,
  a short label and a color from `useSwipeColors()` (`primary`, `success`, `destructive`,
  `neutral`). Swiping most of the way across runs the action without a tap, unless the action sets
  `isFullSwipe: false` (Today's stops: swipe, then tap Remove). Only one row is open at a time.
  VoiceOver can't swipe, so give the row's content `accessibilityActions` for the same actions.
  Used by Today's stops, the Jobs cards and the job sheet's receipts.
- **Undo, not "Are you sure?":** an action that can be reversed runs at once and shows
  `toast.success(…, { action: { label: "Undo", onPress } })`. A toast with a button stays up
  `UNDO_TOAST_MS` (10 s) so there's time to reach it. Only what can't be undone asks first, with the
  native destructive `Alert` (`style: "destructive"`), e.g. deleting a receipt, photo or job.
- **Long-press menus:** use Expo Router's native context menu: `<Link asChild>` with
  `<Link.Trigger>`, `<Link.Menu>` and `<Link.MenuAction icon destructive>` (put Delete in an
  `inline` sub-menu so it gets its own section). Add `<Link.Preview>` with your own content for a
  peek, as the Jobs cards do (`JobPreview`); iOS asks for its height up front, so estimate it.
  For something that isn't a screen (a photo in a grid), point the Link at the screen a tap opens
  and call `event.preventDefault()` in its `onPress` to open it your own way (Photos tab).
- **Haptics:** call `haptics.*` from `@/lib/haptics`, never `expo-haptics` directly:
  `selection` (segmented controls, switches), `swipeThreshold` (fired by `SwipeableRow` where
  letting go does something), `success` (added to today, marked done, a task checked off),
  `finished` (the last task), `medium` (picked up to drag), `error` (error toasts do it).
- **Pull to refresh:** use gesture-handler's `RefreshControl` (`import { RefreshControl } from
"react-native-gesture-handler"`) so it works with gesture-handler lists like Today's
  draggable list. Today's only refreshes the weather (brief and hourly forecasts via
  `refreshForecasts`); it never re-plans the route.

## Data: Convex and Clerk

- **Convex API**: import from the repo's generated code through the `@convex/*` alias:
  `import { api } from "@convex/_generated/api"`, `import type { Doc, Id } from
"@convex/_generated/dataModel"`. Pure helpers in `convex/lib/` can be imported the same way.
- **Fetching**: use the `convex/react` hooks directly – `useQuery`, `useMutation`, `useAction`,
  `usePaginatedQuery`. No TanStack Query: the web app uses it for its persisted cache, but Convex's
  hooks are already live and cached per client, which is all the app needs so far. Pass `"skip"`
  until Convex has the sign-in, so screens don't flash "nothing here":

  ```tsx
  const { isAuthenticated } = useConvexAuth();
  const stops = useQuery(api.jobs.getSelectedForRoute, isAuthenticated ? {} : "skip");
  // undefined = loading
  ```

- **Errors**: show `getErrorMessage(error)` from `@shared/errors` (same helper as the web): it
  passes `ConvexError` messages through and hides raw server errors. `instanceof ConvexError`
  works because there is only one copy of `convex` in the bundle (see Metro below).
- **Auth**: `@clerk/expo` with the session token in the iOS Keychain (`expo-secure-store` via
  `@clerk/expo/token-cache`), so he stays signed in across launches. `useAuth`, `useUser`,
  `useClerk().signOut()` come from `@clerk/expo`. `ConvexProviderWithClerk` gets Convex tokens from
  Clerk's `convex` JWT template, like the web. `useSyncUser` (in the tabs layout) creates his
  `users` row on sign-in, like the web Today page.
- **Two deployments.** Development (Metro, `preview` updates and the live website) uses the
  **dev** deployment; Release builds, TestFlight and `production` updates use **production**.
  Develop and test against dev only. Production changes only with `bun run deploy:backend` from
  the repo root (see "Releasing"); never run `convex dev` / `convex deploy` from `apps/mobile`.

## Shared code

`../../shared/` holds framework-free TypeScript used by both apps (dates, addresses, error
messages, route/today/due-date math, receipt job ranking). Import it with `@shared/*`, e.g.
`import { isStopDone } from "@shared/jobs/today"`. Rules:

- No React, DOM, React Native or Node APIs; only `convex/values` and types from
  `convex/_generated` (relative imports inside `shared/`).
- Tests sit next to the code (`*.test.ts`) and run from the repo root: `bun run test`.
- The web app imports the same files through the same alias.

## App helpers (use these, don't re-create them)

- **Toasts:** `toast.success/error/info(title, { description, action: { label: "Undo", onPress }, duration, id })`
  and `toastError(title, error)` from `@/components/ui/toast`. `toastError` shows a plain message via
  `getErrorMessage`. `<Toaster />` is mounted once in `src/app/_layout.tsx` and draws above sheets.
  Call `await clearToastsBeforePresenting()` before opening a photo picker, camera or scanner:
  iOS ignores those while a toast's overlay window is up.
- **Location:** `getCurrentLocation()` from `@/lib/location` asks for permission and returns
  `{ lat, lng }`, or throws a `LocationError` with a plain message (`describeLocationError`).
  `isLocationSettingsError` tells you when to offer `Linking.openSettings()`.
- **Photos and files** (`src/features/media/`): every way of getting a picture or PDF and sending
  it to Convex storage. Use it rather than calling `expo-image-picker`, the document scanner or
  `expo-document-picker` yourself:
  - `pickPhotos(source, purpose)`: scanner, camera or photo library, for jobs (Add Job, a job's
    Photos tab), with `showPickPhotosError(error, title)` for its errors.
  - `getImage(title)`: one receipt or check. It asks where it comes from (scan, photo, library,
    Files) and explains problems itself.
  - `chooseFiles(purpose, { isMultiple })`: PDFs or pictures from Files. Check sizes with
    `assertFileSize`.
  - `useUploadFile()` returns `(file) => storageId`.

  Every picker takes a `purpose` (`workOrder`, `jobPhoto` or `receipt`, from
  `@shared/media/imageResize`). Pictures come back already downsized to JPEG with the same
  longest side and quality as the web app (1024 px / 70%, 1280 px / 75%, 1536 px / 85%), via
  `downsizeImage`. PDFs come back unchanged. If downsizing fails, the original is sent and a
  warning is logged. In development, each picture logs its size before and after (`[media] …`).
  It lives under `features/` instead of `lib/` because it has hooks and native UI (action sheet,
  alerts) next to its helpers, like a feature, and several features use it.
  Call `clearToastsBeforePresenting()` yourself only for pickers outside this folder; these
  pickers already call it.

- **Directions:** `openDirectionsTo(address)` and `openRouteDirections(stops, homeCoordinates)`
  from `@/lib/directions` open Google Maps links (in the Google Maps app when it's installed),
  built by `@shared/googleMaps`, the same as the web app.

## Native modules

Every native module the app needs is already installed and in the dev client build, so feature
work is JavaScript-only. A rebuild is only needed after adding a native module or changing `app.json`:

| Need                                 | Package                                               |
| ------------------------------------ | ----------------------------------------------------- |
| Apple Maps (in-app map)              | `react-native-maps` (default provider; no Google SDK) |
| Current location                     | `expo-location`                                       |
| Camera / photo library               | `expo-image-picker`                                   |
| Downsizing photos before upload      | `expo-image-manipulator`                              |
| PDFs and other files                 | `expo-document-picker`, `expo-file-system`            |
| Scanning receipts, checks, paperwork | `react-native-document-scanner-plugin` (VisionKit)    |
| Showing images / PDFs                | `expo-image`, `react-native-webview`                  |
| Voice recording / reading replies    | `expo-audio`, `expo-speech`                           |
| Haptics, share sheet, clipboard      | `expo-haptics`, `expo-sharing`, `expo-clipboard`      |
| Liquid Glass surfaces                | `expo-glass-effect`                                   |
| Over-the-air JS updates              | `expo-updates` (see "Updates")                        |

Versions are pinned to the newest releases that both pass Bun's 7-day minimum release age and
are no newer than the installed `expo-modules-core`. Newer precompiled modules can crash at launch
(see Gotchas). `app.json` holds the permission prompts and lists `comgooglemaps` in
`LSApplicationQueriesSchemes`, so "Directions" can check whether the Google Maps app is installed.
To open a place there, use `comgooglemaps://?daddr=<address>&directionsmode=driving`; if it isn't
installed, fall back to `https://www.google.com/maps/dir/?api=1&destination=<address>`.

**Prebuilt dev client for parallel work:** a simulator build of the current native setup is kept
at `~/.t3/nacho-devclient/NachoOS.app` (outside the repo). With JS-only changes, install that
(`xcrun simctl install <udid> ~/.t3/nacho-devclient/NachoOS.app`) and run Metro from your worktree
(`bun run start -- --port <port>`), so you don't need your own Xcode build.

## Testing voice in the Simulator

The Simulator's microphone is the Mac's, which hears nothing useful (and macOS may first ask
whether "SimulatorTrampoline" may use the microphone; until that's answered, starting the mic
times out with "The microphone didn't start"). In development builds a prepared clip can stand in
for the microphone:

```bash
mkdir -p /tmp/voice-clips && cd /tmp/voice-clips      # outside the repo; don't commit clips
say -o route.m4a --data-format=aac "What's on my route today?"
python3 -m http.server 8765 --bind 127.0.0.1
```

Then open `nachoos://?voiceClip=http%3A%2F%2Flocalhost%3A8765%2Froute.m4a` on the Simulator (e.g.
`agent-device open com.complexjty.nachoos "<link>"`). It opens Today and arms the clip; the
next tap on either mic runs the normal Listening → Send flow without touching the microphone and
sends the clip. Add `&voiceMime=text%2Fplain` to make the server reject it (error + Try again).
The link is ignored in release builds (`__DEV__`). Undo every change a test makes: the data is
shared with the live website.

## "Open in Nacho OS" (PDF work orders from Mail and Files)

In Mail or Files he taps Share on a PDF and picks **Nacho OS** in the row of apps. The app opens
on the Add Job sheet with that PDF already being read, exactly like Add Job → "Choose a file".

- `app.json` registers the app as an **Alternate** handler for PDFs (`CFBundleDocumentTypes`,
  `com.adobe.pdf`, `LSHandlerRank: Alternate`), so it is offered in the share sheet but never
  becomes the default PDF viewer. `LSSupportsOpeningDocumentsInPlace` is `false`: iOS hands the
  app its own **copy** of the file (in `tmp/<bundle id>-Inbox/`, or `Documents/Inbox/` on older
  iOS), not a security-scoped link to the original, so there is no access to keep or release.
- iOS opens the app with a `file://` URL. `src/app/+native-intent.tsx` catches it before Expo
  Router tries to route it ("Unmatched route"), keeps it in `features/open-in`, and leaves him
  where he was (or on Today when the app wasn't running). Ordinary `nachoos://` links pass through.
- `useOpenAddJobForOpenedFiles` (root layout) opens Add Job once he's signed in, over whatever is
  showing, a job sheet included. If he was signed out, the file waits until he signs in. If Add
  Job is already open, it just adds the file to its list.
- The Add Job sheet checks the file (a real PDF, under the 15 MB limit), moves it out of the inbox
  into the cache and sends it like a chosen file. Problems show the same plain messages as "Choose
  a file". The cached copy is deleted when its row leaves the list. Each launch deletes copies and
  inbox files left over from before.
- iOS hands "Open in" apps **one** file: with several PDFs selected, Nacho OS is offered but only
  one arrives. (Taking several would need a Share Extension, which needs App Groups, so a paid
  developer account.)

The Info.plist keys are native: **rebuild** the dev client (`bunx expo run:ios`) and, on his
iPhone, a new TestFlight build (see "Releasing"). An old build doesn't
show Nacho OS in the share sheet.

**Testing in the Simulator.** Put PDFs into Files → On My iPhone (outside the repo; don't commit
them):

```bash
UDID=<simulator udid>
FILES="$(xcrun simctl get_app_container $UDID com.apple.DocumentsApp groups \
  | grep FileProvider.LocalStorage | cut -f2)/File Provider Storage"
mkdir -p "$FILES" && cp ~/Desktop/work-order.pdf "$FILES/"
```

Make a test PDF with `cupsfilter work-order.txt > work-order.pdf`. Then in Files: long-press the
PDF → Share → Nacho OS. Try it with the app running, after quitting it, signed out, and with a job
sheet open. Delete the jobs it makes afterwards: the data is shared with the live website. Mail
needs an account set up in the Simulator, so test Mail on the phone. In a development build the
cold start goes through the dev client, which still hands the file over.

## Metro (why `metro.config.js` exists)

The app imports `../../convex` and `../../shared`, which are outside the project, so they're in
`watchFolders`. Those files import `convex/server` / `convex/values`, which would otherwise
resolve to the web app's `node_modules` (a different `convex` version). The config makes every
bare import from outside `apps/mobile` resolve from `apps/mobile/node_modules`, so there is exactly
one copy of `convex`, `react` and `react-native`. TypeScript does the same with `paths` in
`tsconfig.json`. Don't add the repo root to `watchFolders`.

Assets must live inside `apps/mobile` (or a watched folder) to be `require`d; `app.json` may point
at `../../resources` because that's read at prebuild time, not by Metro.

## Scripts

```bash
bun run start       # Metro for the dev client
bun run ios         # expo run:ios
bun run prebuild    # regenerate ios/
bun run update "…"  # publish an over-the-air update to the phones (channel production)
bun run update:preview "…"  # the same to the preview channel (Simulator tests)
bun run testflight  # build and upload to TestFlight (see "Releasing"; -- --archive, -- --dry-run)
bun run phone       # Release build on a connected iPhone (production Convex)
bun run fingerprint # the runtime version updates are published for (see "Updates")
bun run typecheck   # tsc --noEmit (includes the Convex functions the API types point at)
bun run lint        # expo lint (eslint-config-expo)
bun run format      # prettier with the repo root config
```

## Gotchas

- `bun add` refuses versions published in the last 7 days; `expo install --check` may ask for a
  patch that is too new. Use the newest allowed one and note it in the PR.
- **Expo packages must come from the same release.** Some Expo modules ship precompiled
  (`ExpoModulesCore`, `ExpoFileSystem`, `ExpoFont` …). If the age limit lets a newer module in
  but holds back the `expo-modules-core` it was built against, the app builds fine and then
  **crashes at launch** with `dyld: Symbol not found: …ExpoModulesCore…` (check with
  `xcrun simctl spawn <udid> log show --last 2m --predicate 'eventMessage CONTAINS "Symbol not found"'`).
  That's why `package.json` has `"overrides": { "expo-file-system": "58.0.11" }` (the version
  released with expo 58.0.19). Drop the override when upgrading `expo` itself, and after any
  Expo upgrade rebuild and launch once before pushing.
- `react-dom` is a dependency only because `@clerk/expo` imports it; it must be the **exact**
  same version as `react`, or the app shows a red "Incompatible React versions" screen.
- New native packages (camera, location, maps, audio …) need a rebuild, and their permission
  strings belong in `app.json` (plugin options or `ios.infoPlist`). Parallel PRs that add
  packages will conflict in `package.json` / `bun.lock`: resolve by taking main's files and
  re-running `bun add` for your packages.
- Typed routes (`experiments.typedRoutes`) are generated into `.expo/types` by `expo start`;
  before the first start, `href`s are untyped.
- ESLint is pinned to 9: `eslint-plugin-react` (used by `eslint-config-expo`) crashes on ESLint 10.
- `GestureHandlerRootView` wraps the whole app once, in `src/app/_layout.tsx`; don't add another
  around a screen.
- `react-native-draggable-flatlist` 4.0.3 (Today's drag to reorder) is patched
  (`patches/`, `patchedDependencies` in `package.json`, applied by `bun install`): it used
  `InteractionManager`, which React Native 0.88 removed (it threw on every data change: "There was
  an error during concurrent rendering…"), and it passed dependency arrays to Reanimated hooks,
  which Reanimated 4 ignores on native and warned about ("[Reanimated] Dependencies should only be
  used on the web…"). Re-check both when upgrading it; drop the patch if a release fixes them.
