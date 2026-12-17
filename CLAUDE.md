# Isle — project memory for AI assistants

This file is the persistent context any AI assistant (Claude Code, Cursor,
Codex, etc.) should read first when working on this repo. Keep it terse,
factual, and up to date.

---

## 1. What Isle is

**Isle** is a macOS 14+ utility that turns the MacBook notch into a Dynamic
Island AND a live control surface for AI coding agents (Claude Code, Codex,
Cursor, Gemini CLI, Kimi, OpenCode, plus a few Claude-Code-compatible forks:
Qoder, Qwen Code, Factory, CodeBuddy).

Tagline: *Live activities. Live agents. One isle.*

Sold as a personal product by `withmii` (bundle ID `com.withmii.isle`).
macOS App Store distribution is **not** an option — see GPL section below.

## 2. Lineage & licensing — non-negotiable

Isle is a GPL v3 fork. Two upstream projects:

1. **Atoll** — <https://github.com/Ebullioscopic/Atoll> — Dynamic Island for
   Mac. Itself a fork of `boring.notch`. Provides 99% of the visual shell:
   notch geometry, animations, media controllers (Music/Spotify/Amazon/
   YouTube), system HUD, lock screen, settings infrastructure, ~60 manager
   classes.
2. **open-vibe-island** — <https://github.com/Octane0411/open-vibe-island> —
   the coding-agent backend. Provides hook protocols, BridgeServer (Unix
   socket IPC), per-agent installers, transcript discovery, process
   resolution.

Both upstreams are GPL v3 → Isle is GPL v3 → **the binary cannot be sold on
the Mac App Store** (Apple's terms conflict with GPL anti-DRM). Distribution
is DMG via your own hosting only.

**Every file modified from upstream MUST keep the original copyright header**
(`Atoll Contributors`, `boring.notch`). My own new files use a shorter
`Isle (built on Atoll / DynamicIsland)` preamble. The `NOTICE` file at root
documents the dual lineage for GPL compliance.

Files I created from scratch live in:
- `DynamicIsland/managers/AgentHookBridgeManager.swift`
- `DynamicIsland/managers/AgentHookInstallerService.swift`
- `DynamicIsland/managers/AgentPermissionPresenter.swift`
- `DynamicIsland/managers/AgentPermissionSoundPlayer.swift`
- `DynamicIsland/managers/AgentSessionJumpback.swift`
- `DynamicIsland/managers/AgentSessionStore.swift`
- `DynamicIsland/managers/AgentTerminalDetector.swift`
- `DynamicIsland/components/Notch/NotchCodingAgentsView.swift`
- `DynamicIsland/components/Notch/AgentPermissionSheet.swift`
- `DynamicIsland/components/Settings/CodingAgentsSettings.swift`
- `DynamicIsland/components/Live activities/CodingAgentAttentionLiveActivity.swift`
- `DynamicIsland/components/Onboarding/CodingAgentsOnboardingView.swift`
- `DynamicIsland/models/PermissionHistoryEntry.swift`
- `DynamicIsland/extensions/Color+Hex.swift`
- `DynamicIsland/extensions/View+SiriGlow.swift` (breathing glow modifier, shared by agent live activities)
- `DynamicIsland/helpers/NotchGlassSurface.swift` (frosted behind-window blur for the open notch)
- `DynamicIsland/extensions/View+EdgeFade.swift` (mask-based scroll-edge fades, replaces black paint-over gradients)
- `DynamicIsland/components/Notch/NotchDockView.swift` (floating tab dock below the open panel)
- `DynamicIsland/components/Tabs/NotchTabCatalog.swift` (shared tab-list builder for TabSelectionView + NotchDockView)
- `DynamicIsland/components/UI/SiriDotsSpinner.swift` (Siri-style glowing dots spinner)
- `DynamicIsland/managers/AppleWeatherKitService.swift`
- `DynamicIsland/MediaControllers/PodcastsController.swift`
- `DynamicIsland/managers/PrintJobManager.swift`
- `DynamicIsland/components/Printing/PrintLiveActivity.swift`
- `DynamicIsland/printing/IslePrintQueueReader.h` / `.m` (ObjC ↔ libcups bridge)
- `scripts/import-atoll.sh` + `scripts/merge-strings.py` (upstream merges, see §2.1)
- `scripts/embed-isle-hooks.sh`
- `scripts/release.sh`
- `scripts/make-dmg.sh` + `scripts/dmg/`
- `scripts/exportOptions.plist`

### 2.1 Merging a new Atoll release

Isle is based on **Atoll v3.1.0**. The local branch `upstream/atoll` holds one
snapshot commit per merged Atoll release (its message names the upstream SHA),
starting at the fork point `e0b343a`. Those snapshots are ancestors of Isle, so a
new release is an ordinary three-way merge:

```sh
GIT_LFS_SKIP_SMUDGE=1 git clone https://github.com/Ebullioscopic/Atoll ../atoll
git branch upstream/atoll <latest "Atoll snapshot" commit in git log>   # if missing
./scripts/import-atoll.sh ../atoll v3.2.0
git merge upstream/atoll
./scripts/merge-strings.py      # the string catalog, never by hand
```

- **Merge such a PR with "Create a merge commit".** Squash or rebase drops the
  snapshot parent, and the next merge starts over from the 2026-05 fork point.
- Atoll's real history is not used: it holds Git LFS pointers GitHub would refuse,
  and weighs ~160 MB. The paths that never enter Isle (icons, appcasts, CI, READMEs)
  are listed in `import-atoll.sh`.
- Never take: update channels, `AtollUpdaterDelegate`, `CustomUpdaterViews/`, the
  Extensions settings tab and its Marketplace link, `AppIconDev`, the
  `disable-library-validation` entitlement (only needed for unsigned builds).
- Keep ⇧⌘C for the clipboard history. Atoll moved it to ⇧⌘V with a one-time migration
  (`migrateClipboardShortcutToV`), which Isle removed.
- After merging, rebrand "Atoll" in user-facing strings (keep `AtollExtensionKit`
  and the `atoll.*` RPC names) and `com.ebullioscopic.atoll*` Keychain services.
- Then look for features both sides now have: git does not report those.

The vendored open-vibe-island source lives in
`Packages/IsleCore/.vendor/open-vibe-island/` — **read-only reference**, not
shipped. Gitignored.

## 3. Architecture

```
DynamicIslandAI/                     ← project root
├── DynamicIsland.xcodeproj          ← the app target (descends from Atoll)
├── DynamicIsland/                   ← app sources, mostly upstream Atoll
│   ├── DynamicIslandApp.swift       ← @main App + AppDelegate
│   ├── ContentView.swift            ← 2900+ lines, the notch UI dispatcher
│   ├── DynamicIslandViewCoordinator.swift
│   ├── managers/                    ← ~60 .shared singletons (Atoll style)
│   │   ├── AgentSessionStore.swift          ← Isle: @Published sessions store
│   │   ├── AgentHookBridgeManager.swift     ← Isle: owns BridgeServer
│   │   ├── AgentHookInstallerService.swift  ← Isle: per-agent install router
│   │   ├── AgentTerminalDetector.swift      ← Isle: walks process tree
│   │   ├── AgentSessionJumpback.swift       ← Isle: focus terminal
│   │   ├── AgentPermissionSoundPlayer.swift ← Isle: audio cue
│   │   ├── AgentPermissionPresenter.swift   ← Isle: floating-window mode (unused; v1 uses inline)
│   │   ├── PrintJobManager.swift            ← Isle: polls CUPS, drives print live activity
│   │   └── ScreenRecordingManager.swift     ← upstream + DisplayLink whitelist patch
│   ├── printing/
│   │   └── IslePrintQueueReader.h / .m      ← Isle: ObjC ↔ libcups bridge (in bridging header)
│   ├── MediaControllers/
│   │   ├── PodcastsController.swift         ← Isle: M8 add
│   │   └── (AppleMusic/Spotify/Amazon/YouTube/NowPlaying — upstream)
│   ├── components/
│   │   ├── Notch/
│   │   │   ├── NotchCodingAgentsView.swift  ← Isle: the Agents tab
│   │   │   └── (NotchHomeView, NotchTerminalView, …, upstream)
│   │   ├── Live activities/
│   │   │   └── CodingAgentAttentionLiveActivity.swift ← Isle: closed-notch badge
│   │   ├── Printing/
│   │   │   └── PrintLiveActivity.swift      ← Isle: closed-notch printer badge ("1 of 1")
│   │   ├── Settings/
│   │   │   ├── CodingAgentsSettings.swift   ← Isle: Settings → Coding Agents pane
│   │   │   └── SettingsView.swift           ← upstream, patched to add the tab case
│   │   └── Onboarding/
│   │       └── CodingAgentsOnboardingView.swift ← Isle: onboarding step
│   ├── DynamicIsland-Bridging-Header.h      ← imports AudioBridge.h + printing/IslePrintQueueReader.h
│   ├── enums/generic.swift                  ← patched: added `.codingAgents` to NotchViews
│   ├── models/Constants.swift               ← patched: Defaults keys for the integration
│   ├── Assets.xcassets/
│   │   ├── AppIcon.appiconset               ← user's Isle icon
│   │   ├── MenuBarIcon.imageset             ← user's menubar icon (template)
│   │   └── claudeicon / codexicon / cursoricon / geminiicon imageset
│   └── opencode-plugin.js                   ← Isle: JS plugin shipped to ~/.config/opencode/
├── Packages/
│   └── IsleCore/                    ← SwiftPM, local dep
│       ├── Package.swift            ← library + IsleHooks + IsleSetup executables
│       └── Sources/
│           ├── IsleCore/            ← 33 .swift files, ~10k lines (all GPL v3)
│           │   ├── AgentSession.swift / AgentEvent.swift / AgentMetadataStubs.swift
│           │   ├── Claude/ Codex/ Cursor/ Gemini/ Kimi/ OpenCode/  ← per-agent
│           │   ├── Terminal/        ← Warp SQLite reader, process resolver, locator
│           │   ├── IPC/             ← BridgeTransport + BridgeServer + clients
│           │   ├── Models/          ← SessionState, AgentIntentStore, …
│           │   ├── Hooks/           ← HookHealthCheck, HookSkipConfiguration
│           │   ├── Utilities/       ← TimedCache, WorkspaceNameResolver
│           │   └── ActiveAgentProcessDiscovery.swift
│           ├── IsleHooks/main.swift          ← CLI: hooks ⇒ socket forwarder
│           ├── IsleSetup/main.swift          ← CLI: install/uninstall hooks
│           └── .vendor/open-vibe-island/     ← vendored source (gitignored)
├── scripts/
│   ├── embed-isle-hooks.sh          ← Xcode Run Script: copy + codesign CLIs into bundle
│   ├── release.sh                   ← one-shot: build + archive + notarize + DMG + appcast
│   └── exportOptions.plist          ← Developer-ID export config
├── docs/
│   ├── auto-update-strategy.md      ← Sparkle workflow when you're ready to ship updates
│   └── m9-xcode-setup.md            ← one-time Xcode steps
├── Updates/appcast.xml              ← Sparkle feed (empty stub for v1)
├── NOTICE                           ← GPL lineage attribution
├── CHANGELOG.md                     ← user-facing release notes; release.sh feeds it to Sparkle's <description>
├── README.md / CONTRIBUTING.md
└── LICENSE                          ← GPL v3
```

### Data flow when Claude triggers a permission

```
Terminal: `claude` running
    │
    │ Claude PreToolUse hook fires
    ▼
~/.claude/settings.json points to:
~/Library/Application Support/Isle/bin/IsleHooks --source claude
    │
    │ reads JSON payload on stdin, encodes via BridgeTransport
    ▼
Unix socket at ~/Library/Application Support/openisland/bridge.sock
    │
    ▼
BridgeServer (running inside Isle.app, started at launch)
    │
    │ decodes envelope → handleClaudeHook → builds PermissionRequest
    │ → emit(.permissionRequested(…))
    │ → localState.apply(event)
    │ → onSessionsChanged?(localState.sessions)   ← M7.8 callback
    ▼
AgentHookBridgeManager.shared (hops to MainActor)
    │
    ▼
AgentSessionStore.applyLiveSnapshot(sessions)
    │
    │ @Published sessions = merged   ← didSet fires
    │   ├─ reconcilePermissionTracking → starts expiry timer + plays sound
    │   └─ handleAttentionTransition → switches coordinator.currentView = .codingAgents
    ▼
SwiftUI re-renders:
    • CodingAgentAttentionLiveActivity (closed notch) — orange brand badge
    • NotchCodingAgentsView (open notch, Agents tab) — pulsing card +
      inline Yes/No buttons + suggested-rule pills + expiry bar
    │
    │ User clicks "Yes"
    ▼
AgentSessionRow.resolve(.allowOnce())
    │
    │ AgentSessionStore.recordUserDecision(.allowed, for: sessionID)
    │ AgentHookBridgeManager.resolvePermission(sessionID, resolution)
    ▼
BridgeServer.resolvePermission (public method)
    │
    │ queues to internal serial queue
    │ self.handle(.resolvePermission(…), from: fakeClientID)
    │   → resolvePendingClaudeInteraction → writes directive back over socket
    │ onSessionsChanged?(localState.sessions)   ← explicit re-notify after resolve
    ▼
AgentSessionStore receives cleared sessions
    │
    │ didSet detects permissionRequest cleared
    │   → moves entry to permissionHistory with .allowed verdict
    │   → clears permissionStartTimes
    ▼
UI clears: badge gone, pulse stops, card normal, history row appears
    │
    ▼
Back in terminal: Claude receives the directive, executes the tool, continues
```

## 4. Critical conventions

### Bundle ID and product name
- App bundle ID: `com.withmii.isle` (Release) / `com.withmii.isle.dev` (Debug)
- Product name: `Isle.app`
- Display name: `Isle`
- Helpers install path on user disk: `~/Library/Application Support/Isle/bin/IsleHooks` (current) with fallback to `OpenIsland`/`VibeIsland` paths for users migrating from upstream.

### BridgeSocketLocation — NOT rebranded
The Unix socket still lives at `~/Library/Application Support/openisland/bridge.sock`. This is intentional: rebranding requires migration logic for users with running hooks pointing at the old path. Deferred to v1.x.

### AtollExtensionKit dependency — kept as-is
`https://github.com/Ebullioscopic/AtollExtensionKit` is the one external GPL dep we kept. Provides extension types (`AtollLiveActivityDescriptor`, `AtollDistributedNotifications`, etc.) that other apps use to push content into the notch. Forking would mean maintaining a parallel kit; not worth it for v1.

### Synchronized Xcode groups
Atoll uses `PBXFileSystemSynchronizedRootGroup`. New `.swift` files dropped into `DynamicIsland/managers/` or `DynamicIsland/components/...` are auto-picked-up by the build. No pbxproj editing needed for source additions.

### Sparkle enabled (auto-update live)
- `Info.plist` has `SUEnableAutomaticChecks = true`, a real `SUPublicEDKey`, and
  `SUFeedURL = https://raw.githubusercontent.com/rgranet/isle/isle-main/Updates/appcast.xml`.
- `SPUStandardUpdaterController(startingUpdater: true, …)` in `DynamicIslandApp.init()`.
- **The production feed is the `isle-main` branch**, NOT `main` — `SUFeedURL` points
  at `isle-main`'s `Updates/appcast.xml` via GitHub raw. DMGs are hosted as GitHub
  Release assets (`v<version>` tag); the appcast enclosure URLs point there and are
  EdDSA-signed by `release.sh` (`sign_update`, must match `SUPublicEDKey`).
- **Deploying an update = adding the generated `<item>` to `isle-main`'s appcast**
  (newest-first), then pushing `isle-main`. raw.githubusercontent caches ~5 min.
  `main` keeps a mirror copy of the appcast for reference, but installs never read it.
- See `docs/auto-update-strategy.md`.

### DisplayLink false positive (recording indicator)
`ScreenRecordingManager` was producing a permanent red recording indicator because `CGSIsScreenWatcherPresent()` returns true whenever DisplayLink Manager is running (legitimately driving an external monitor). Patched: a `knownBenignScreenWatchers` set is checked first; if DisplayLink / Duet / Synergy / spacedesk / Luna Display is running, the indicator is suppressed. Trade-off: real screen recordings won't be flagged while one of those apps runs.

## 5. Build & release

### Local Debug
- Open `DynamicIsland.xcodeproj` in Xcode 16+
- Cmd-R → runs the Debug target signed with `Apple Development`

### Tests
```sh
swift test --package-path Packages/IsleCore
xcodebuild test -project DynamicIsland.xcodeproj -scheme DynamicIsland \
    -destination 'platform=macOS' -only-testing:DynamicIslandTests
```
`DynamicIslandTests` comes from Atoll and is hosted by the Debug app. While hosting,
the app starts nothing (`AppRuntimeEnvironment.isHostingUnitTests`), so the tests can
run next to an installed Isle. Do not run `DynamicIslandUITests` beside one.

### Release (signed + notarized DMG)
```sh
./scripts/release.sh 1.0.0
```
Takes 5-15 min. Steps:
0. **Validates release notes**: extracts the `## <version>` section from
   `CHANGELOG.md` up front. No section → aborts in seconds (before the long
   build/notarize), so you never ship an update without a changelog.
1. `swift build -c release --package-path Packages/IsleCore` (CLIs)
2. `xcodebuild archive` → signed .app via Developer ID
3. `xcodebuild -exportArchive` per `scripts/exportOptions.plist`
4. zip + `notarytool submit --wait` (.app)
5. `stapler staple` (.app)
6. `scripts/make-dmg.sh` (DMG with an Applications shortcut and drag-to-install
   background; drives Finder, artwork in `scripts/dmg/`). `REUSE_APP=1` skips
   steps 1-5 to repackage an app already exported for that version.
7. `notarytool submit --wait` (DMG) — DMG container needs its own ticket
8. `stapler staple` (DMG)
9. Generates `Isle-<version>.appcast.xml` stub — **with release notes baked in**
   as the item's `<description>` (the changelog Sparkle shows before installing),
   rendered from `CHANGELOG.md` → HTML (`<ul><li>`, light/dark styling).

### Release notes / changelog
- **`CHANGELOG.md` (repo root) is the single source of truth** for what users
  see in Sparkle's "Update Available" dialog. One `## <version>` section per
  release, `- ` bullets, English. Keep `## Unreleased` at the top while working;
  rename it to the version number before running `release.sh`.
- `release.sh` does the extraction + HTML rendering + `<description>` injection
  automatically (see the "Release notes" block near the top of the script).
- Shown to users in Sparkle's "Update Available" dialog (auto-update is live —
  see "Sparkle enabled" above). Full details: `docs/auto-update-strategy.md` →
  "Release notes".

### Prerequisites for release.sh
- Apple Developer Program (`Developer ID Application` cert in Keychain)
- Stored notarytool credential: `xcrun notarytool store-credentials ISLE_NOTARY --apple-id … --team-id U4F34B3YF9 --password APP_SPECIFIC_PASSWORD`
- `scripts/exportOptions.plist` has the right team ID (`U4F34B3YF9`)
- `Info.plist` `SUPublicEDKey` matches the Sparkle private key in your Keychain

### Embed Run Script in Xcode
Xcode → DynamicIsland target → Build Phases → Run Script phase named "Run Script" (or rename to "Embed IsleHooks + IsleSetup"). Already configured. Inputs:
- `$(SRCROOT)/Packages/IsleCore/.build/release/IsleHooks`
- `$(SRCROOT)/Packages/IsleCore/.build/release/IsleSetup`

Outputs:
- `$(BUILT_PRODUCTS_DIR)/$(CONTENTS_FOLDER_PATH)/Helpers/IsleHooks`
- `$(BUILT_PRODUCTS_DIR)/$(CONTENTS_FOLDER_PATH)/Helpers/IsleSetup`

Script: `"${SRCROOT}/scripts/embed-isle-hooks.sh"`

**Critical**: the script codesigns the helpers with `--options runtime` so they have hardened runtime enabled (Apple notarization requirement). Without this, notarization fails.

## 6. Adding a new coding agent

To add support for, e.g., a new agent called "Foo":

1. **Agent identity** — add `case foo` to `AgentTool` enum in `Packages/IsleCore/Sources/IsleCore/AgentSession.swift`, with `displayName`, `shortName`, `brandColorHex`.
2. **Per-agent backend** — port (or write) hook handler, installer, metadata in `Packages/IsleCore/Sources/IsleCore/Foo/`. Use `Claude/` as template.
3. **Wire installer** — add `.foo` branch to `AgentHookInstallerService.runInstall / runUninstall / fetchStatus` in `DynamicIsland/managers/`.
4. **Wire bridge handler** — add `handleFooHook` to BridgeServer if needed.
5. **Icon asset** — drop `fooicon.imageset` in Assets, add to `CodingAgentAttentionLiveActivity.iconAssetName(for:)`.
6. **Settings UI** — no change needed; `AgentTool.allCases` is iterated automatically by `CodingAgentsSettings`.
7. **Config consent dialog path** — add `.foo` case to `AgentInstallRow.configFilePathDescription` in `CodingAgentsSettings.swift`.

## 7. Gotchas

- **Hover-open detection is fragile.** Any new live activity view in ContentView's else-if chain MUST avoid `.contentShape(Rectangle())` and `.frame(height:)` pinning — they swallow hover events and break the notch. Mirror `MusicLiveActivity` structure (3-section HStack derived from `vm.effectiveClosedNotchHeight`).
- **New tabs must be declared in several places.** `NotchViews`, `NotchTabCatalog`, `NotchOpenDestination` (the "Open to" setting), `notchTabContentSize` (height) and `notchTabTakesKeyboardInput`. All but the catalog are exhaustive switches, so the compiler points them out.
- **Opening order.** `vm.open()` goes to Agents first when a session needs an answer, then to the running terminal command, then to the "Open to" tab.
- **Scroll inside notch closes it.** Any new tab view MUST call `vm.setScrollGestureSuppression(true, token:)` and `vm.setAutoCloseSuppression(true, token:)` on hover (and `false` on disappear). See `NotchCodingAgentsView.updateSuppression`.
- **5-second polling overwrites hook state.** `AgentSessionStore.refreshSessions` now preserves `isHookManaged` sessions explicitly. Don't bypass.
- **Resolve doesn't go through `emit()`.** BridgeServer's `handle(.resolvePermission)` mutates `localState` directly. My public `resolvePermission(sessionID:resolution:)` re-fires `onSessionsChanged` manually after `handle` returns — don't remove that.
- **Demo sessions concept is gone.** A simulation feature was added then removed at user's request. Code is clean of `.demo` origin branches now.
- **Atoll attribution in GPL headers.** A bulk `Atoll → Isle` sed pass overwrote those once; we restored them. If you ever do another bulk rebrand, exclude `* Atoll Contributors`, `* Modified and adapted for Atoll`, etc.
- **Dock badge title equality is fragile.** macOS Catalyst apps ship `CFBundleDisplayName` prefixed with invisible Unicode bidi marks (e.g. WhatsApp = `‎WhatsApp` with `U+200E`). `DockBadgeReader.strippingBidiMarks()` normalises titles before the dictionary insert. If you add a new app to `MessagingApp.dockTitles` and it "silently fails to match", check the raw title in Settings → Messaging → Raw Dock badges (debug).
- **WeatherKit needs portal setup, not just the entitlement.** `DynamicIsland.entitlements` carries `com.apple.developer.weatherkit`, but the native `WeatherService` only authenticates when the App ID (`com.withmii.isle` **and** `com.withmii.isle.dev`) has the **WeatherKit** capability enabled in the Apple Developer portal AND the build embeds a provisioning profile that includes it. Since Isle ships Developer-ID (non-App-Store), `release.sh` signing must embed that profile (`--provisioning-profile` / `embedded.provisionprofile`). Until the portal step is done, **even local Debug builds fail to codesign** because automatic signing can't add a capability the App ID doesn't have. The code degrades gracefully at runtime — `AppleWeatherKitService.fetch` throws when unauthenticated and both `NotchWeatherManager` and `LockScreenWeatherManager` fall back to Open-Meteo — but the *build/sign* step is the hard gate. WeatherKit's ToS also require visible "Weather" attribution + legal link; currently surfaced only in Settings → Weather footer (notch/lock-screen attribution UI is a TODO).
- **`activityUpdated(.running)` preserves pending approval state by design.** SessionState's `preservesActionableState` heuristic refuses to clear `permissionRequest` when a generic `.running` activity event arrives mid-approval. The only way out is `actionableStateResolved` / `sessionCompleted` / a new `permissionRequested`. Every PostToolUse / PostToolUseFailure path in `BridgeServer` MUST emit `actionableStateResolved` before `activityUpdated`, otherwise stale permission cards stick on screen when the user answers in the terminal TUI.
- **Liquid glass notch surface (progressive).** The open notch renders `NotchGlassSurface` (an `NSVisualEffectView`, `.hudWindow` + `.behindWindow`, forced `vibrantDark`) under a **vertical gradient**: opaque black from the top to ~42 % of the height (content zone keeps full contrast), then melting to `Defaults[.notchLiquidGlassDimming]` black at the bottom edge so the blurred wallpaper glows through the rounded corners. A thin white rim (`notchGlassEdgeHighlight`, gradient stroke, clear at top) marks the bottom glass edge. See `ContentView.notchSurfaceBackground`, gated by `Defaults[.enableNotchLiquidGlass]`. **Do NOT use the private `NSGlassEffectView` (`LiquidGlassBackground`) for the notch**: inside the borderless notch window its backdrop doesn't blur at all — content behind shows through razor-sharp (tried, reverted). And do NOT flat-dim the whole panel (uniform tint over blur) — it reads as a muddy gray wash (also tried, reverted). `NotchGlassSurface` overrides `hitTest` to return nil so hover-open/click detection keeps working, shapes itself via `maskImage` (behind-window blurs ignore superlayer masks), and gets `padding(.top, -cornerRadius)` so its rounded top corners never carve into the clip silhouette. Closed notch stays opaque black (hardware blend). The notch shadow comes from `notchSilhouette`, a black shape behind the content; while the glass is showing its interior is cut out, otherwise it would sit behind the blur. **Widget content must never paint opaque black over itself**: the upstream scroll-edge fades (black `LinearGradient` overlays on ScrollViews) rendered as ugly dark bands on the glass — they were all replaced with `fadedVerticalEdges` / `fadedHorizontalEdges` (`View+EdgeFade.swift`), which fade the content via a transparency mask instead. Any new scrollable notch widget must use those, never a painted gradient.
- **The notch window is always dark.** `DynamicIslandWindow` pins `darkAqua`, since its surface is black in light mode too. Semantic colors (`.secondary`, `labelColor`) are therefore safe in notch views, and popovers opened from the notch are dark as well.
- **Floating dock geometry is reserved in `addShadowPadding`.** `NotchDockView` (gated by `Defaults[.enableNotchDock]`, hidden in minimalistic mode) floats below the open panel via `.overlay(alignment: .bottom).offset(y: notchDockGap + notchDockHeight)` in `ContentView.mainLayoutBase`. The vertical room for it comes from `notchDockReservedHeight(isMinimalistic:)` folded into `addShadowPadding` (`sizing/matters.swift`) — that one function feeds every window-sizing site (`calculateRequiredNotchSize`, `vm.open()`, etc.). **Critical: the dock reservation must NEVER be included in the height proposed to the panel** (`ContentView.rootContentMaxHeight` deliberately excludes it): greedy tab layouts (Weather fills whatever height it is offered) would grow into the dock strip and the dock would overlap the panel. The window is taller than the panel's proposal; the dock overlay hangs in that extra strip, with `dockDropOffset(panelHeight:)` (GeometryReader-measured) pulling it up as a last-resort clamp so it can never leave the window. Switching from a taller tab to a shorter one shrinks the panel under the cursor — every hover-exit path waits for `isWithinTabSwitchGrace` (1 s after a tab switch): `handleHover`, the 100 ms hover poll and the retained-exit watchdog, so the notch doesn't slam shut mid-navigation. `isMouseOverOpenNotchHitArea` (used by the last two) also counts the dock strip. Hover: the panel's interaction `.contentShape` is `notchInteractionShape` — the notch silhouette UNIONED with the dock strip (`NotchWithDockHoverShape`, a path extending below the view's bounds) while the dock is visible, so hovering the dock counts as hovering the notch and the auto-close never races the click. Do NOT try a separate `onHover` + auto-close-suppression on the dock instead: the 100 ms close timer fires before the dock hover registers and the notch slams shut. Tab list comes from `NotchTabCatalog.tabs()` (shared with `TabSelectionView`); the header hides `TabSelectionView` when the dock is enabled. The notch printer badge (`PrintLiveActivity`, fed by `PrintJobManager` polling every 2 s, gated by `Defaults[.enablePrintListener]`) reads the CUPS queue through `printing/IslePrintQueueReader.{h,m}` — `cupsGetJobs` for active jobs plus a per-job IPP `Get-Job-Attributes` request for `job-media-sheets[-completed]` (falls back to impressions). Swift never imports `<cups/cups.h>`; the ObjC `.m` does, and only Foundation types cross into Swift via the bridging header. **Linking needs `OTHER_LDFLAGS = -lcups`** in the app target (both Debug + Release build settings in the pbxproj) — without it you get undefined `cupsGetJobs`/`ippNewRequest` symbols at link time. CUPS APIs are Apple-"deprecated" but still the only supported queue reader, so the `.m` wraps everything in `#pragma clang diagnostic ignored "-Wdeprecated-declarations"`. The `1 of 1` page label only appears when the driver reports sheet counts; otherwise the badge shows with a spinner. The bridge does blocking IPP calls, so `PrintJobManager` polls off the main queue (`pollQueue`) and hops back to `@MainActor` to publish. App sandbox is OFF, so connecting to the local cupsd socket just works; if it's ever re-enabled, CUPS access will need a sandbox exception.

## 8. Known limitations / deferred work

- **Per-pane jumpback** (Warp pane UUIDs, iTerm2 window IDs) is roughed in via `AgentTerminalDetector` but only focuses the *app*, not the specific tab. The vendored `WarpSQLiteReader` is ready to use.
- **Status line installer** (`ClaudeStatusLineInstallationManager` from IsleCore) is ported but not surfaced in Settings UI.
- **OpenCode plugin** (`opencode-plugin.js` in bundle) still references the old `OPEN_ISLAND_SOCKET_PATH` env var — works because BridgeServer also still listens on that path. Rebrand together when the socket location is migrated.
- **macOS system UNUserNotification** as fallback when Isle isn't running on the active display — not implemented.
- **Multi-session attention** works but the closed-notch badge only shows the first attention session. Pulse logic could be smarter for >1.
- **Sparkle hosting** — auto-update is live: `SUFeedURL` points at `isle-main`'s `Updates/appcast.xml` via GitHub raw, DMGs hosted on GitHub Releases. The old `https://updates.withmii.com/isle/appcast.xml` is no longer used. (Note: the `<channel><link>` inside the appcast still reads the withmii URL cosmetically — harmless.)
- **Bluetooth HUD animations missing** — when pushing the initial commit to `github.com/rgranet/isle`, all Git LFS files were dropped (they were never resolved locally, just pointer stubs from the shallow Atoll clone). The repo no longer ships the AirPods/Beats 3D `.mov` animations in `DynamicIsland/BluetoothHUDAnimations/` (airpods, airpodsGen3/Gen4/Max/Pro/Pro3, beatssolo, beatsstudio) nor `DynamicIslandSamples/dynamicislandscreenrecord.gif`. `.gitattributes` was also emptied so no new LFS tracking is active. **TODO**: source replacement assets (record them, grab from Atoll upstream, or supply Isle-branded ones), drop them back into `DynamicIsland/BluetoothHUDAnimations/` with the same filenames, and commit them as regular binaries (no LFS) — they are small enough.

## 9. Useful one-liners

```sh
# Reset onboarding for testing
defaults delete com.withmii.isle.dev firstLaunch 2>/dev/null
defaults delete com.withmii.isle firstLaunch 2>/dev/null

# See what's in Claude's settings.json
cat ~/.claude/settings.json | python3 -m json.tool | grep -A 4 hooks

# Verify managed binary exists
ls -la ~/Library/Application\ Support/Isle/bin/

# Kill any running Isle before debugging
pkill -f "Isle\.app" ; sleep 1

# Re-run notarization on an existing DMG (if it failed partway)
xcrun notarytool submit build/release/<version>/Isle-<version>.dmg \
    --keychain-profile ISLE_NOTARY --wait
xcrun stapler staple build/release/<version>/Isle-<version>.dmg

# Inspect a notarization failure
xcrun notarytool log <submission-id> --keychain-profile ISLE_NOTARY
```

## 10. Version history (high level)

| Version | What landed |
|---|---|
| 1.0.0 | Initial public release. All 10 coding agents recognised, hook install for 6 (Claude+forks, Codex, Cursor, Gemini, Kimi, OpenCode), Podcasts media controller, full attention UX (sound + expiry bar + history), Welcome onboarding step, signed + notarized DMG, Sparkle disabled. |
| 1.1.0 | Weather notch tab (Open-Meteo + wttr.in, shares lock-screen widget defaults), messaging-app monitor (WhatsApp / Teams / Slack / iMessage / Discord via Dock badge AX read), notification-text-behind-physical-notch fix on multi-display setups. |
| 1.1.1 | WhatsApp Dock title matching: strip invisible Unicode bidi marks (`U+200E` LRM etc.) in `DockBadgeReader` because WhatsApp's `CFBundleDisplayName` is `‎WhatsApp`. Discord noise fix: per-app `acceptsNonNumericBadge` (Discord = `false`) so the gray "any server unread" dot no longer fires a notif — only the numeric badge (DMs / @mentions) does. |
| 1.2.0 | Apple Weather (WeatherKit) as the **default** weather provider, with Open-Meteo / wttr.in kept as automatic fallbacks. New `AppleWeatherKitService` wraps native `WeatherService`, maps `WeatherCondition` → WMO codes so it reuses `OpenMeteoSymbolMapper` icons + `NotchWeatherView` tints. Wired into both `NotchWeatherManager` (notch tab) and `LockScreenWeatherManager` (lock-screen widget); both silently fall back to Open-Meteo if WeatherKit is unauthenticated. Added `com.apple.developer.weatherkit` entitlement. **Requires** the WeatherKit capability enabled for `com.withmii.isle`(+`.dev`) in the dev portal + an embedded provisioning profile — see Gotchas. |
| 1.1.2 | Discord Canary / PTB / Development variants supported (`dockTitle: String` → `dockTitles: [String]` in `MessagingApp`). Teams "work or school" variant. Empty states for Messages + Agents tabs made visible (was `.tertiary` ≈ invisible on dark notch). Stale permission-request fix: PostToolUse / PostToolUseFailure of Claude / Codex / OpenCode now emit `actionableStateResolved` before `activityUpdated`, so a card no longer sticks around after the user answered in the terminal TUI. Debug "Raw Dock badges" section added to Settings → Messaging for future per-app tuning. |
| 1.2.4 | Settings polish: fullscreen-exception toggles moved Media → General as iOS-style switches, About cleanup (GitHub link → `rgranet/isle` + light-mode-visible template logo, Donate → pricing page, new Website button), messaging toggles as colored switches. New **print live activity**: `IslePrintQueueReader` (ObjC bridge to libcups, `cupsGetJobs` + IPP `Get-Job-Attributes`) feeds `PrintJobManager` (2 s poll) and `PrintLiveActivity` — a closed-notch printer badge with "1 of 1" page progress, gated by `Defaults[.enablePrintListener]` (Settings → General → Printing). Links `libcups` via `OTHER_LDFLAGS = -lcups`. Build 20. |

| 1.2.5 | Calendar: "more below" chevron on the events/reminders list (geometry-based, hidden once scrolled to bottom) in both `StandaloneEventCardList` and the compact `EventListView` (List → ScrollView+LazyVStack). Lyrics: Apple Music tracks now try **embedded** lyrics first via AppleScript (`lyrics of current track`) with LRCLIB fallback (`fetchLyricsResolving`), placeholder track no longer queried, `[Lyrics]` diagnostics added. Settings sidebar reorg: Messaging Apps → Productivity, Stats → System, Developer = Terminal+Coding Agents; new **Contributors** tab (Info group, thanks MrS1n3D) with donate/GitHub links; FR localized. **Release notes pipeline**: `CHANGELOG.md` → `release.sh` injects per-version `<description>` HTML into the appcast so Sparkle shows a changelog before each update. Build 21. |

| 1.3.0 | **Liquid-glass design pass.** Progressive glass surface on the open notch (`NotchGlassSurface`: `NSVisualEffectView` `.hudWindow`/`.behindWindow`/`vibrantDark`, shaped via `maskImage`) — black over the content zone, melting to frosted glass at the bottom edge, with a luminous rim; toggle + bottom-darkness slider in Settings → Appearance → Open Notch. **Floating dock** (`NotchDockView` + shared `NotchTabCatalog`): tab capsules detached below the open panel plus a circular Settings button, hover handled by a notch⊍dock union hit-test shape, height reserved in `addShadowPadding` but excluded from the panel's layout proposal. Widgets integrated with the glass: scroll-edge fades converted from painted black gradients to transparency masks (`View+EdgeFade`), note editor lost its opaque canvas, Timer got the missing scroll-to-close suppression. New `SiriDotsSpinner` + shared `.siriGlow` modifier (replaces 5 copy-pasted blur+pulse recipes). Arrival banners: single-line label below the camera cutout, 80 pt expansion. **Isle mascot** (wave / sleeping / default / alert) on the welcome screen, Agents + Messages empty states, and as the menu bar template icon. Build 24. |
| 1.3.1 | macOS 27 compatibility fixes ported from Atoll 3.0: empty AirPlay list no longer traps (`AppleMusicAirPlayManager.parseDevices`), the notch window falls back to another display instead of `alphaValue = 0` when the saved screen name doesn't match (`NSScreen.notchHostScreen`), global mouse-moved monitor replaces `.onHover` while hidden in fullscreen (`needsFullscreenPointerMonitor` in `ContentView`; unlike Atoll it also handles the hover exit, since Isle has no exit watchdog). `SystemOSDManager` kills rather than SIGSTOPs an OSDUIHelper that is showing a HUD, and restores it synchronously on quit. Clipboard history honours the nspasteboard.org concealed / transient / auto-generated markers. `MemoryUsageMonitor` compares the physical footprint, not resident size. `ClaudeTranscriptDiscovery` resumes from the last complete line of a changed transcript and drains an autorelease pool per chunk. Build 25. |
| 1.4.0 | Merge of Atoll v3.1.0 (from the fork point, between 2.1 and 2.2): word-by-word lyrics, TIDAL / NetEase / QQ Music / Cider, per-app volume, Keep Awake, LLM usage tab, calendar views, settings export, redesigned onboarding and settings, ~500 unit tests. Isle's 1.3.1 ports replaced by Atoll's own versions. Notch window pinned to `darkAqua` (readable text in light mode). See §2.1. Build 26. |

Future versions should append rows here.

---

**When you (an AI assistant) start a new session on this repo, read this whole
file before touching code.** Then check `git log --oneline | head -30` for the
freshest decisions that may not yet have made it into this document.
