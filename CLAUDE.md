# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Source of truth
- GitHub: github.com/wr/mojito
- Linear project: Mojito (id: 08a62212-7546-4dee-b7c4-0ffed3fff097), Personal team (key `W`, issue IDs `W-123`)
- Branch prefix: wells/
- PR mode: ready

## What this is

Mojito is a macOS menu-bar utility (`ee.wells.Mojito`, deployment target 14.0) that expands `:emoji:` shortcodes into real emoji in any text field anywhere on macOS. It hooks `CGEventTap` to watch keystrokes globally, runs a state machine over the events, and uses synthetic keyboard events to delete the typed `:query:` and insert the chosen emoji.

## Commands

```bash
# Regenerate Xcode project after editing project.yml or adding/removing Swift files
xcodegen generate

# Debug build (signed with the local "Mojito Dev" identity).
# Debug builds use bundle ID `ee.wells.Mojito.dev`, product name "Mojito Dev",
# and produce "Mojito Dev.app" — so dev TCC grants stay separate from the
# released Mojito.app. The dev build inherits the release app's UserDefaults
# as a fallback layer (see Sources/Mojito/App/main.swift).
xcodebuild -project Mojito.xcodeproj -scheme Mojito -configuration Debug -destination 'platform=macOS' build

# A post-build phase rsyncs Mojito Dev.app to /Applications and — if the app
# was already running — auto-kills + relaunches it so the new binary takes
# over. Cold builds (app not running) don't auto-launch; start manually:
open "/Applications/Mojito Dev.app"

# Full release (Developer ID signing → notarize → staple → Sparkle-sign DMG → draft gh release → push version bump → publish → push gh-pages → bump Homebrew cask).
# APPLE_TEAM_ID and GITHUB_REPO come from your shell env (e.g. ~/.zshrc or a local .envrc).
scripts/release.sh <version>

# One-time dev environment setup: creates a stable self-signed "Mojito Dev" identity
# in the user keychain so TCC grants survive rebuilds.
scripts/setup-dev-signing.sh

# Rebuild the bundled emoji DB from emojibase (SHA-pinned; mismatched checksums abort)
python3 scripts/build_emoji_db.py

# Refresh Resources/Localizable.xcstrings after adding/changing UI strings.
# Xcode IDE syncs on build; this is the headless equivalent.
scripts/sync-localizable.sh

# Launch Mojito Dev in a specific locale to spot-check translations
# without changing your system language. Kills any running dev instance
# first so SingleInstanceCoordinator doesn't terminate the new launch.
scripts/run-locale.sh fr   # or ja, ar, zh-Hans, etc.

# Run the unit test suite (xcodegen + xcodebuild test). Also wired into the
# pre-push hook below — activate once per clone with the line under it.
scripts/run-tests.sh
git config core.hooksPath .githooks
```

## Testing

Pure-logic unit tests live under `Tests/MojitoTests/` and use Apple's Swift
Testing framework (`@Test` / `#expect`). `scripts/run-tests.sh` regenerates
the Xcode project and runs `xcodebuild test`; the `.githooks/pre-push` hook
calls it, so a failing test blocks `git push` once the hook is enabled.
The script passes `MOJITO_INSTALL_DEV_APP=NO`, which skips the Debug
post-build install to `/Applications`, so a test run never replaces or
restarts the installed Mojito Dev. CI (`.github/workflows/ci.yml`) runs the
same script, signed ad-hoc, on a `macos-26` runner for every PR and push to
`main`, alongside the localization and telemetry checks.

What's worth testing here: anything pure-logic with no AppKit / AX /
CGEventTap dependency — `TriggerStateMachine`, `FzyScorer`, `FuzzyMatcher`,
`EmojiDatabase`, `SkinTone`, `EmoticonTable`, `AmbientEmoticonTable`,
`SymbolsDatabase`, the regex paths in `ExclusionStore`. What's NOT worth
testing in this repo: anything that touches `AXUIElement`, `CGEventTap`,
`NSPanel`, synthetic `CGEvent` posting, or the focused-element cache —
those need a live AX-permitted environment and tend to break in ways unit
tests don't catch anyway.

`Sources/Mojito/App/main.swift` short-circuits into a bare runloop when
`XCTestConfigurationFilePath` is set, so the test bundle can load into the
host app without firing up the menubar / single-instance / event-tap
machinery.

### End-to-end (live) — the Arc typing harness

The CGEventTap path *is* testable end-to-end, just not as a unit test. Launch a
Debug build with `MOJITO_E2E_LOG=1` and `DebugRecorder` mirrors its activity log
into the unified log (subsystem `ee.wells.Mojito`, category `e2e`); a harness
then drives a real app and asserts on it. `scripts/e2e/arc-typing-regression.sh`
does exactly that for the Arc keystroke-drop class of bug (W-555): it types into
fresh Arc tabs and asserts zero `keyMonitor tapLost reason=timeout`. Needs Arc
installed + `Mojito Dev.app` granted Accessibility/Input Monitoring; see
`scripts/e2e/README.md`. The env flag is a no-op without the var, so production
never logs. Reusable for other Arc regressions via the same `e2e` log stream.

### Things that have bitten us repeatedly

- **You MUST run `xcodegen generate` after**: adding/removing/renaming a `.swift` file, changing `project.yml`, or touching anything under `Resources/` that's referenced by the build phase. `xcodebuild` will appear to succeed against a stale project without picking up new files.
- **SourceKit cross-file diagnostics lie.** Editing a Swift file in this repo regularly produces `Cannot find type 'PickerViewModel'` / `Cannot find 'PrefsKey'` diagnostics for symbols defined in sibling files. They resolve at build time. Trust `xcodebuild`, not SourceKit, when verifying correctness.
- **Do not switch to ad-hoc signing (`-`).** The "Mojito Dev" self-signed identity is what keeps Accessibility / Input Monitoring TCC grants stable across rebuilds. Every ad-hoc rebuild gets a fresh cdhash and TCC treats it as a different app.
- **Debug builds have their own bundle ID (`ee.wells.Mojito.dev`).** This is intentional — it keeps the dev build's TCC grants, login-item registration, and ⌘-Tab presence fully separate from any released `Mojito.app` on the same Mac. You'll need to grant Accessibility + Input Monitoring once to `Mojito Dev.app` (separately from `Mojito.app`); they'll persist across rebuilds because the "Mojito Dev" code-signing identity is stable. Sparkle is disabled in Debug so the dev build doesn't try to update itself to the release.
- **Tests that need a `UserDefaults` suite must get it from `ScratchDefaults`** (`Tests/MojitoTests/ScratchDefaults.swift`), held as a stored property of the suite. Never `UserDefaults(suiteName: "mojito.tests.…")`: every run leaves a plist in `~/Library/Preferences` that cfprefsd keeps rewriting even after `removePersistentDomain` + deleting the file (W-1030 cleaned up ~5,800 of them).
- **Don't bump the emoji DB by re-running `build_emoji_db.py` alone.** The script pins SHA256 digests of upstream emojibase files in `EXPECTED_SHA256`. Bumping requires manual review + paste of new digests (the script explains the procedure in its header).
- **`SUPublicEDKey` in `project.yml` must be set before any release.** It's substituted into `Resources/Info.plist` at build time via the `info.properties` block, and `scripts/release.sh` aborts if it's empty. Generate via `./bin/generate_keys` (Sparkle stashes the private key in the login keychain, prints the public key; paste public into `project.yml`).

## Architecture

### Trigger loop

The keystroke pipeline is:

```
KeyMonitor (CGEventTap, .cgSessionEventTap)
   ↓ TriggerInput
TriggerStateMachine (.idle / .capturing(query:))
   ↓ TriggerAction (+ consumesKey)
Engine.apply(action:)
   ↓
TextInserter (synthetic CGEvents) — or one of the easter-egg effects under Sources/Mojito/App/
```

`KeyMonitor.start()` is asserted to run on the main queue via `dispatchPrecondition`. This is load-bearing: the tap's runloop source is added to `CFRunLoopGetCurrent()`, which means the C callback fires on the main thread. The `Engine` delegate methods are declared `nonisolated` and use `MainActor.assumeIsolated` to dispatch synchronously — this is what lets the callback's return value (consume vs pass through) depend on state-machine output. Do not switch to `Task { @MainActor in … }` here; you lose the synchronous return semantics.

### Two insertion modes

`TriggerAction.insertEmoji(query:mode:)` carries an `InsertMode`:

- **`.fromPicker`** — user pressed Return / Tab. The terminating key was consumed (`consumesKey: true`), so the focused app has `:query` (no closing colon) when `Engine.insert` runs synchronously. Delete `query.count + 1` chars and replace.
- **`.exactMatch`** — user typed the closing `:`. The colon was *not* consumed; it passes through. `Engine.apply` defers via `DispatchQueue.main.async` so the closing colon lands in the focused app first, then deletes `query.count + 2` chars. Before falling through to `database.exact(key)`, the exact-match path consults `EggIndex.id(forExactQuery:)` so a registered easter-egg trigger fires instead of inserting an emoji. If neither path matches, the typed `:query:` stays as-is (no surprise replacement). See the easter-egg section below for why those triggers are hashed instead of inlined.

`TriggerAction.checkEmoticon(query:terminator:)` fires when a cancel char (space/punctuation) ends capture. `Engine.handleEmoticon` looks up the table in `EmoticonTable` and decides whether to consume the terminator (e.g. `:)` — terminator is part of the emoticon) or preserve it (e.g. `:D ` — space is just a delimiter).

### Picker

`PickerWindow` is an `NSPanel` (borderless, non-activating, `.statusWindow` level) hosting a SwiftUI `PickerView`. `Engine` defers `show(near:)` by one runloop tick after a keystroke so the focused app processes the key (caret moves) before we ask AX where the caret is — otherwise AX returns stale coordinates.

`FocusedElementCache` is a singleton that maintains the active app's focused `AXUIElement` via an `AXObserver` subscribed to `kAXFocusedUIElementChangedNotification`. `CaretLocator` and `AppContext.focusedFieldIsSecure` read from the cache to avoid a synchronous cross-process AX call on every `:` trigger. `AppDelegate` eagerly initializes the singleton at launch.

### Emoji search

`EmojiDatabase.indexed` is an array of `IndexedEmoji`, each carrying a real `Emoji` plus precomputed `EmojiHaystack` entries (lowercased `[Character]` arrays for every shortcode + label). This is built once at DB load. `FuzzyMatcher.search` iterates `database.indexed` and runs `FzyScorer.score(needle:haystack:)` — a Swift port of John Hawthorn's fzy scoring algorithm. Critically, the search loop **never allocates strings**.

Cost scales with total haystack count (~24k for the English corpus: shortcodes + labels + tags). Measured ~1.3 ms per keystroke on an M-series Mac for a 2+ char query, single-threaded on the main thread — against ~0.9 ms for the 15.6k-haystack corpus before semantic keywords landed. Adding preferred locales or another keyword source moves that number roughly linearly, so benchmark before growing the corpus again; absolute figures drift with machine load, so always measure old and new in the same session.

`FuzzyMatcher.relevanceFloor` drops any match scoring below 0.60 per needle character. Without it a query with no real answer still fills the picker, because across ~24k haystacks something always matches as a scattered subsequence (`:yeet:` → 🐞, via y‑e‑e‑t inside "lady beetle"). The value is a tolerance dial, not a clean separator — a one-character typo costs about what a junk subsequence scores, so it's set permissively enough to keep `roket` → 🚀. It's measured on the *unbonused* fzy score, so the +6.0 alias bonus can't smuggle a junk match past it, and checked before the frequency boost so usage can't either.

Semantic keywords in `t` come from two upstreams, merged by `build_emoji_db.py`: emojibase's literal CLDR tags, and Emoogle's concept keywords (MIT) which cover associations CLDR omits (`deploy` on 🚀, `ghosting` on 👻). Emoogle keys are emoji characters with inconsistent FE0F, and its phrases contain spaces and punctuation that `:query:` can't capture — `emoji_key()` and `normalize_keyword()` handle both. Emojibase's own tags are deliberately **not** run through `normalize_keyword` (it would eat the keycap digit tags `0`–`9` and `-1`).

Special "pinned" rows are appended after the fzy results when the lowercased query hashes to an entry in `EggIndex.prefix` (which already covers 3+ char prefixes of every registered easter-egg trigger). The pinned hexcode is the opaque id (`k01`, `k02`, …) returned by `EggIndex`, so `Engine.insert` and `PickerView` route on that id without ever string-matching the keyword. Symbols (★ ⌘ ⌥ etc.) live in `SymbolsDatabase.all`, swept once per launch, and get appended to the corpus only when the Symbols trigger is enabled. The sweep is slow and its first access blocks, so `SymbolsDatabase.warmInBackground()` builds it off the main thread: at launch when Quick Access holds a used or pinned symbol (`AppDelegate`), and when the Symbols trigger is turned on mid-session (`Engine`'s prefs observer). Call `all` or `byHexcode`, never `indexed()`, outside tests.

### Skin tone

`Emoji.supportsSkinTone` is decoded from `k: bool` in `emoji.json`, populated by `build_emoji_db.py` from emojibase's `skins` array. `SkinTone.apply(to:)` inserts the modifier **after the first scalar** of the emoji string — not appended at the end. This matters for ZWJ sequences: `🧔‍♀️` (U+1F9D4 ZWJ U+2640 FE0F) + dark modifier must become `🧔🏿‍♀️` ([1F9D4, 1F3FF, 200D, 2640, FE0F]), not `🧔‍♀️🏿`. The Engine and the picker preview both go through `SkinTone.apply(to:)`.

### Easter eggs

Mojito ships a handful of hidden effects triggered by specific `:keyword:` shortcodes. The triggers and display strings are *deliberately obfuscated* in source:

- `Sources/Mojito/EmojiDB/EggIndex.swift` stores only SHA-256 hashes of the lowercased trigger words (and their 3+ char prefixes). Lookups go through `EggIndex.id(forExactQuery:)` / `.id(forPrefix:)`, which return opaque ids.
- `Sources/Mojito/App/EggStrings.swift` carries the human-readable display strings (banner labels, picker pinned-row text) as XOR-masked bytes.

Goal: `strings <binary>` and a casual repo skim won't surface the list. The hard rule in [Style guidelines → Easter eggs in writing](#easter-eggs-in-writing--hard-rule) below governs how (and how little) to talk about them outside the obfuscated source.

`scripts/build_egg_strings.py` regenerates `EggStrings.swift` from a plaintext `label  text` list piped in via stdin. The plaintext list lives on your disk only — never commit it. The script header explains the XOR encoding and rotation procedure. To add a new egg, also add its hashed forms to `EggIndex.swift` (the script does not currently emit those — they're added by hand alongside the new effect's Swift file).

`Sources/Mojito/App/EasterEggTracker.swift` keeps per-egg "discovered" state in `UserDefaults` and, on first discovery, fires the `AchievementBanner` overlay and the `DiscoveryFanfare` sound (a synthesized square-wave arpeggio — no asset blob). The individual effects each live in their own Swift file under `Sources/Mojito/App/`; the file list is intentionally not enumerated here — see the directory if you need to find one.

### GIF search (KLIPY) — embedded key

`:::` opens the GIF picker (`Sources/Mojito/GifPicker/`), backed by KLIPY. The KLIPY API key gets baked into the binary at build time and resolves at runtime via `KlipyAPI.apiKey` in this priority order: `UserDefaults[mojito.klipyApiKey]` → `KLIPY_API_KEY` env var → `EmbeddedKlipyKey.value` (compiled-in). Empty string at all three → picker shows "API key required".

KLIPY's integration terms shape the picker: the idle prompt must read "Search KLIPY", results are shown in the order returned (only `type: "ad"` rows are skipped, and none are requested), and no `customer_id` is sent. Test keys are capped at 100 requests/hour — production access is requested in KLIPY's partner panel.

`scripts/build_klipy_key.py` writes `Sources/Mojito/GifPicker/EmbeddedKlipyKey.swift` from `$KLIPY_API_KEY` or `KLIPY_API_KEY=...` in the gitignored `.env`. Bytes are XOR-masked (rolling key starting at `0x5C`) — same shape as `EggStrings.swift`, so `strings <binary>` won't surface the key and a casual repo skim turns up nothing. This is obfuscation, not encryption — a determined reverser can recover it; the bar is "not visible to anyone scrolling through the binary". The generated .swift file is gitignored.

Wiring lives in `project.yml`: `options.preGenCommand` runs the script before xcodegen scans `Sources/Mojito` (so fresh clones bootstrap correctly), and `targets.Mojito.preBuildScripts` re-runs it per build so editing `.env` flows through without an explicit `xcodegen generate`. The script no-ops when content is unchanged, so builds aren't churned.

### Security / signing posture

- Dev (`Resources/Mojito.dev.entitlements`) carries `cs.disable-library-validation` so the self-signed identity can load Xcode-signed SwiftPM dylibs.
- Release (`Resources/Mojito.entitlements`) is minimal (just `app-sandbox: false`). Library validation stays on — defense against dylib injection.
- `release.sh` re-signs every helper inside `Sparkle.framework` (XPC services, `Updater.app`, `Autoupdate`) explicitly with the Developer ID identity + hardened runtime + secure timestamp. The default SwiftPM-produced signatures use Sparkle's distribution identity and Apple's notary rejects them.
- The release script bumps both `MARKETING_VERSION` (semver, drives `CFBundleShortVersionString` and `sparkle:shortVersionString`) and `CURRENT_PROJECT_VERSION` (integer build number, drives `CFBundleVersion` and `sparkle:version`). Sparkle's version comparison uses the build number, not the marketing version — confusing these caused the v0.1.1 → v0.1.2 update flow to silently no-op the first time.

### What's persisted

UserDefaults only. Keys live in `PrefsKey`. Notably: `usageCounts` (hexcode → int) drives the fuzzy match's frequency boost; `pausedUntil` (timeIntervalSince1970) is read at launch by `AppDelegate` to restore pause state; `firstLaunchDate` is stamped once on the very first launch and shown as "User since" in About. The only thing transmitted off-device is the anonymous daily ping (see Telemetry below) — counts only, no identifiers.

### Telemetry / public stats

Mojito sends one anonymous ping per install per UTC day. Every install sends the base ping (app version, macOS major version, chip type, language, and the unique-install flags); the usage stats (emoji counts, insertion totals, feature settings, favorites, skin tone) ride along unless the user turns off "Share anonymous usage stats" (default on). There is no consent prompt. The payload is counts only: no identifier, no timestamp, no free text (GIF search terms are dropped on-device); the server discards the IP. It's all public at mojito.wells.ee/stats.

- `Sources/Mojito/Telemetry/` — `TelemetryStore` accumulates the daily deltas in UserDefaults (the `mojito.telemetry.pending.*` keys); `TelemetryUploader` batches them once a day at launch (`AppDelegate.uploadIfDue()`), POSTs to the Worker, and clears the deltas on a 2xx. Recording calls sit on the insert path (`Engine.recordUsage` → emoji/symbol, plus gif/emoticon/egg hooks) and short-circuit when usage stats are off.
- **Debug builds never upload** (`#if DEBUG` → `uploadsEnabled = false`). Recording still happens locally, but the send is suppressed — so your own dev-build usage never appears in the public stats. Don't chase a "my inserts aren't counted" ghost: it's by design.
- `stats-worker/` — the Cloudflare Worker (`POST /ingest`, `GET /api/stats.json`) backed by a D1 database of per-UTC-day rollups (`stats-worker/schema.sql`). Published output is pure marginals. The stats *page* (`stats.html` + `stats-live.js`) lives in the **`mojito-site`** repo, not here.
- Metric caveat: the schema stores **no identifiers**, so `active` is one tick per install per UTC day. `macsSharingStats` in `/api/stats.json` sums it over 30 days — person-days, up to ~30× the real headcount, not a unique-user count. Real unique counts come from the usage flags (`TelemetryUploader.usageFlags`): each ping says whether it's the install's first ever / this UTC week / this UTC month, and the worker sums those into the `new` / `weekly` / `monthly` kinds of `totals_daily` — exact new-install, WAU and MAU counts with no identifier, published as `installs` in `/api/stats.json`. They only see installs on a release that sends the flags; `usageReporting` counts flag-carrying pings so `installs.*.coverage` says how complete a period is. `active` counts every ping, so anything derived from usage stats needs the `sharing` kind (pings that carried them, published as `avgDailySharing`) as its denominator, not `active`. The community discovery counter only moves on genuine (non-achievement) discoveries.

### Onboarding / Settings windows

Both windows route through `DockIconManager.windowDidOpen()` / `.windowDidClose()`, which ref-counts visible non-menubar windows and toggles `NSApp.setActivationPolicy(.regular / .accessory)` accordingly. When any settings/onboarding window is open, Mojito has a dock icon and shows in ⌘Tab; when the last closes, it drops back to a pure menu-bar app.

`OnboardingRoot` keeps one `OnboardingStage` (a drawn backdrop, never the user's own desktop picture) behind every step and only changes its height. The later steps put an SF Symbol `StepIcon` on it. Only the welcome step has stand-in apps (`DemoApps`), whose sample text is deliberately English in every language; their window chrome follows macOS 27 (edge-to-edge sidebars). `DemoPicker` hosts the real `PickerView` / `GifPickerView` with the real `PanelPositioner` placement, on bundled GIFs, all drawn at `DemoPicker.scale` because the apps are smaller than life. It can't use the pickers' `PopoverGlass`: clear glass turns see-through in an active window, which the real panels never are, so it has a frosted material matched to them. Check it with the app in front. The real pickers open, move and close in a single frame and the text swap is instant, so don't add animation to either in the demo.

Each kind of shortcut has its own practice screen, and `OnboardingStep.all(for:)` leaves out the ones that are turned off. Don't count steps from `allCases`.

On the last screen the backdrop fills the window, and the app icon sends out a pulse that leaves the window lit green from behind the icon (`WindowGlow`). `ScreenGlow` carries the same pulse on across the whole display, over the menu bar and Dock, then fades away. It's a click-through panel under the onboarding window, which is raised above everything while it's there. `RippleView` draws the rings in both, so they line up at the window's edge. Each pulse on the display needs `stayAwake`: macOS redraws an animation only about once a second while it's wholly behind a solid window, as these rings are at first. Clicking the icon sends another. With Reduce Motion the glow only fades in and out. The backdrop is green on every screen, so `StepIcon` tints stick to its own hues (green, yellow, teal).

The permissions step opens System Settings and docks `SettingsGuide` beside it. `SettingsWindows` works out which step the user is on from the sizes of System Settings' windows, which need no permission to read; it never touches their contents. If a macOS update changes those sheets, the guide still shows every step but may highlight the wrong one.

To look at a step without redoing setup, pass its number (and, in Debug builds, pretend permissions with `none`, `limited`, `control` or `full`):

```bash
MOJITO_ONBOARDING_ACCESS=none "/Applications/Mojito Dev.app/Contents/MacOS/Mojito Dev" \
  -mojito.onboarding.complete NO -mojito.onboarding.step 1
```

`SettingsRoot` uses a `NavigationSplitView` with a manually-managed `NSWindow` (not SwiftUI's `Settings` scene, which is flaky for `.accessory` apps). A small `WindowAccessor` `NSViewRepresentable` reaches up to the hosting `NSWindow` to set `.title` dynamically based on the selected sidebar tab.

## File layout (where to look)

- `Sources/Mojito/App/` — entry point, `Engine`, easter-egg effects + `EasterEggTracker` / `AchievementBanner` / `DiscoveryFanfare` / `EggStrings` (see Easter eggs above), `Shortcuts.swift` (KeyboardShortcuts pause hotkeys), updater, dock-icon manager
- `Sources/Mojito/KeyMonitor/` — `CGEventTap` wrapper + state machine
- `Sources/Mojito/Picker/` — NSPanel + SwiftUI picker + caret positioning
- `Sources/Mojito/EmojiDB/` — emoji/emoticon/symbol data + `FzyScorer` + `EggIndex` (hashed easter-egg lookups)
- `Sources/Mojito/Context/` — frontmost-app/URL detection + focused-AX-element cache
- `Sources/Mojito/Inserter/` — synthetic-keystroke insertion
- `Sources/Mojito/Permissions/` — AX + Input Monitoring permission polling/prompting
- `Sources/Mojito/Exclusions/` — apps / URL patterns Mojito stays out of
- `Sources/Mojito/MenuBar/` — `NSStatusItem` controller
- `Sources/Mojito/Onboarding/`, `Sources/Mojito/Settings/` — SwiftUI window content
- `Sources/Mojito/Telemetry/` — anonymous daily-ping store and uploader (see Telemetry above)
- `Sources/Mojito/Util/PrefsKey.swift` — every UserDefaults key in one place
- `stats-worker/` — Cloudflare Worker + D1 schema for the public usage stats (ingest + `/api/stats.json`); the front-end page lives in the `mojito-site` repo
- `scripts/` — `release.sh`, `setup-dev-signing.sh`, `run-tests.sh`, `build_emoji_db.py`, `build_egg_strings.py`, `build_klipy_key.py`, `update_appcast.py`, `upload_release_asset.sh`, `update_homebrew_cask.sh`, `sync-localizable.sh`, `translate-localizable.py`, `run-locale.sh`
- `bin/` — vendored `generate_keys` and `sign_update` from Sparkle (committed so release doesn't depend on DerivedData being intact)
- `Resources/` — Info.plist, entitlements, emoji.json, AppIcon.icns, easter-egg assets

## Style guidelines

### Code comments

Be brief. Comment only when the *why* isn't obvious from the code itself —
hidden constraints, subtle invariants, workarounds for specific bugs, behavior
that would surprise a reader. Describe what the code *is*, not what you did or
which user request prompted it. Don't reference tasks, fixes, or callers
("added for X", "handles the case from W-NN") — that belongs in commit
messages / PR descriptions and rots as the code evolves. If removing the
comment wouldn't confuse a future reader, don't write it.

### Easter eggs in writing — hard rule

**Easter-egg specifics never leak outside the obfuscated source.**
A reader of the GitHub repo, issue tracker, branch list, PR list, or
release page should be unable to enumerate the eggs or work out what any
of them does. This is load-bearing for the discovery design implemented
in `EggIndex.swift` (hashed triggers) and `EggStrings.swift` (XOR-masked
display strings).

**Allowed**, anywhere — a bare CRUD acknowledgment and nothing else:

> *added easter eggs* · *fixed easter eggs* · *updated easter eggs* ·
> *removed easter eggs* · *easter-egg polish*

**Forbidden** in commit messages, PR titles/descriptions, branch names,
release notes, tag annotations, Linear issues/comments, GitHub issues,
and code comments:

- The trigger keyword (or any substring or partial spelling of it).
- The egg's display title (e.g. the name shown in About after discovery).
- The opaque id (`kNN`).
- The count of eggs added / changed / removed.
- A description of what the egg does — visual, sound, game, etc.
- A glyph, emoji, or icon associated with it.
- Hints, themes, references, allusions, category, era, or source material.
- The filename of the effect's Swift file (the names spoil the egg).

In short: if a curious onlooker could use what you wrote to narrow down
*which* egg or *what* it does, don't write it. When in doubt, leave it
out. If you need to discuss a specific egg in a place that will be
visible outside the source, *don't* — refactor the discussion into the
code itself (where the obfuscation already lives) or skip it.

## Issue tracking & workflow

The Linear + Git workflow lives in the `linear-workflow` skill (`~/.claude/skills/linear-workflow/`). The `## Source of truth` block at the top of this file scopes it to this repo.

Mojito-specific notes:

- **Project URL:** https://linear.app/wells-riley/project/mojito-c138ddd4ca3b
- **Statuses available:** Backlog, Todo, Todo (AI), In Progress, In Review, Done, Canceled, Duplicate.
- **Branches:** `wells/w-NN-short-slug` (lowercase `w-NN` + kebab slug — matches Linear's auto-generated `gitBranchName`).
- **Commits / PR titles:** reference the uppercase ID (e.g. `W-42: fix caret position on Sonoma`) so Linear auto-links.
- **Always open a PR**, even for solo work — don't push directly to `main`. One commit per logical change.
- **GitHub issues → Linear:** Linear's native GitHub Issues Sync files each new issue in the Personal team; `.github/workflows/linear-project.yml` then moves it into the Mojito project (needs the `LINEAR_API_KEY` repo secret).
