# Changelog

Notable changes to Mojito, newest first. Each `## vX.Y.Z` section is the
single source of truth for that release: `scripts/release.sh` extracts it for
both the GitHub Release body and the Sparkle update notes shown in the in-app
updater.

## v1.12.2

## Fixed
- Typing `:)` in Outlook no longer leaves an extra colon before the emoji. ([#287](https://github.com/wr/mojito/pull/287))

## v1.12.1

## Fixed
- Fixed a visual glitch in onboarding. ([#282](https://github.com/wr/mojito/pull/282), [#284](https://github.com/wr/mojito/pull/284))
- Fixed an issue with automatic updates. ([#285](https://github.com/wr/mojito/pull/285))

## v1.12.0

## New
- Onboarding has been redesigned for macOS 27.3. ([#279](https://github.com/wr/mojito/pull/279))

## Fixed
- Shortcodes no longer get stuck off in a text field after the app is slow to respond, as reported in Outlook. Before, Mojito could take the field for a password field and stay out until you clicked somewhere else. ([#278](https://github.com/wr/mojito/pull/278))
- Fixed a crash that could happen while one of Mojito's own windows was in front. ([#279](https://github.com/wr/mojito/pull/279))

## v1.11.0

## New
- Setup walks you through the new permission steps in macOS 27.3. It names each System Settings page and button the way your Mac shows them, in your language, lists Mojito under Recently Requested, and warns you if you picked Choose Apps, which leaves Mojito unable to type. ([#259](https://github.com/wr/mojito/pull/259), [#260](https://github.com/wr/mojito/pull/260), [#273](https://github.com/wr/mojito/pull/273), [#274](https://github.com/wr/mojito/pull/274))
- The welcome screen's demo shows symbols and GIFs as well as emoji. ([#261](https://github.com/wr/mojito/pull/261))
- Questions and ideas have a home: the Wells Workshop Discord, linked from the last setup step and from Settings → About. ([#265](https://github.com/wr/mojito/pull/265), [#275](https://github.com/wr/mojito/pull/275))

## Changed
- Anonymous stats are simpler. Every Mac sends one anonymous ping a day with its app version, macOS version, chip type and language, and whether it's the Mac's first report ever, this week or this month. There's no identifier. "Share anonymous usage stats" now controls only the usage counts sent with that ping; if you turned it off, it stays off. The one-time stats prompt is gone. ([#269](https://github.com/wr/mojito/pull/269))

## Fixed
- Shortcodes and the emoji browser shortcut work in Chrome and Vivaldi text fields. Before, Mojito could treat every field there as a possible password field and stay out. ([#272](https://github.com/wr/mojito/pull/272))
- In Chrome text areas with VoiceOver or another assistive app running, the picker opens under the cursor instead of a line below it. ([#276](https://github.com/wr/mojito/pull/276))
- The welcome screen's title fits on one line in longer translations. ([#262](https://github.com/wr/mojito/pull/262))

## v1.10.2

## New
- Site exceptions now apply in five more browsers people are moving to from Arc: Search, Ora, Nook, Ardia, and Crest. ([#253](https://github.com/wr/mojito/pull/253))
- Symbols you use now show up in Quick Access, the way emoji do. ([#247](https://github.com/wr/mojito/pull/247))

## Fixed
- Clearing a half-typed shortcode with Cmd+A then Delete, Cmd+Delete, or Option+Delete no longer stops the next `:` from opening the picker. ([#255](https://github.com/wr/mojito/pull/255))
- Cmd+A, Cmd+X, Cmd+V, and Cmd+Z are now recognized on French, German, Dvorak, and other non-US keyboard layouts. ([#256](https://github.com/wr/mojito/pull/256))
- The Quick Access grid in Settings updates right away when you turn Symbols on or off, and turning Symbols on no longer delays the first `:`. ([#248](https://github.com/wr/mojito/pull/248))

## v1.10.1

## New
- New installs get symbols on their own `::` trigger instead of mixed into emoji results. Existing setups are unchanged. ([#225](https://github.com/wr/mojito/pull/225))
- Anonymous stats now also say whether this is a Mac's first report ever, this week, or this month, so the public stats page can show real weekly and monthly user counts, still with no ID. ([#221](https://github.com/wr/mojito/pull/221))

## Fixed
- On macOS 27.2 in light mode, the picker, emoji browser, Quick Access, and GIF panel are no longer see-through with their edges cut off. ([#237](https://github.com/wr/mojito/pull/237))
- The emoji browser no longer leaves a sliver under its tab bar on macOS 14 and 15, and keeps its top spacing when search results scroll. ([#217](https://github.com/wr/mojito/pull/217), [#218](https://github.com/wr/mojito/pull/218))
- Pasted GIFs are named `mojito-….gif` instead of `klipy-….gif`. ([#241](https://github.com/wr/mojito/pull/241))

## v1.10.0

## New
- **GIF search now uses KLIPY:** `:::` searches KLIPY instead of GIPHY. What you type after `:::` now goes to KLIPY to fetch GIFs, and you can still turn GIF search off in Settings → General. ([#208](https://github.com/wr/mojito/pull/208))
- **A native look on macOS 26 and later:** the picker, emoji browser, and GIF panel now match the system emoji picker and menus, with the same glass, corners, and selection highlight. ([#214](https://github.com/wr/mojito/pull/214))

## Fixed
- The emoji and GIF pickers no longer open one line too high, over the text you're typing, when you type at the end of a document in TextEdit and similar apps. ([#209](https://github.com/wr/mojito/pull/209))
- Holding or tapping Backspace past an empty search no longer deletes text in the app underneath. The emoji browser and the sticky picker (Shift+Return) now stay open until you press Escape. ([#199](https://github.com/wr/mojito/pull/199), [#203](https://github.com/wr/mojito/pull/203))
- The emoji browser's search caret appears as soon as the grid opens and sits right against what you've typed. ([#197](https://github.com/wr/mojito/pull/197), [#202](https://github.com/wr/mojito/pull/202))
- On macOS 14 and 15, the picker, emoji browser, and GIF panel have properly rounded corners and shadows instead of a grey rectangle behind them. ([#196](https://github.com/wr/mojito/pull/196))

## v1.9.1

## Fixed
- Mojito now triggers reliably in Slack and other Electron apps, including right after they launch. Before, shortcodes there worked only some of the time. ([#190](https://github.com/wr/mojito/pull/190), [#194](https://github.com/wr/mojito/pull/194))
- An emoji inserted at the very start of an empty Slack message no longer flashes and disappears. ([#193](https://github.com/wr/mojito/pull/193))

## v1.9.0

## New
- **Search by what you mean, not just what it's called:** `:deploy:` finds 🚀, `:ghosting:` finds 👻, `:urgent:` finds 🚨. Around 8,300 everyday-concept keywords were added on top of the official emoji names. ([#183](https://github.com/wr/mojito/pull/183))
- **Inflected words work too:** `:ghosted:`, `:deployed:`, `:launching:`, and `:parties:` now find what you'd expect. ([#185](https://github.com/wr/mojito/pull/185))

## Fixed
- A query with no real match now shows nothing instead of an unrelated emoji. `:yeet:` used to return 🐞, because those four letters happen to appear scattered through "lady beetle". ([#183](https://github.com/wr/mojito/pull/183))

## v1.8.1

## New
- **Install with Homebrew:** `brew install --cask wr/tap/mojito`. ([#167](https://github.com/wr/mojito/pull/167))

## Fixed
- Keystrokes are no longer dropped when the frontmost app hangs or is slow to respond — most visible in Arc. ([#175](https://github.com/wr/mojito/pull/175), [#177](https://github.com/wr/mojito/pull/177))
- Trimmed a rare hitch on the first `:` trigger by keeping accessibility work off the keystroke path. ([#165](https://github.com/wr/mojito/pull/165))

## v1.8.0

## New
- **Insert several emoji in one go:** hold Shift when picking — Shift+Return, Shift+Tab, or Shift+click — and the picker stays open for the next one. Type to search again, plain Return to insert and close. Works in the shortcode list and the full browser grid. ([#163](https://github.com/wr/mojito/pull/163))
- **Custom aliases:** map your own `:word:` to any emoji or symbol in Settings ▸ Aliases — they work alongside the built-in shortcodes. ([#161](https://github.com/wr/mojito/pull/161))

## Fixed
- Per-site exclusions now match subdomains of plain URL patterns (`example.com` covers `app.example.com`). ([#160](https://github.com/wr/mojito/pull/160))
- Per-site exclusions now work in Arc, whose tab URL isn't exposed the usual way. ([#159](https://github.com/wr/mojito/pull/159))
- Shortcut recording in Settings ends cleanly when the window loses focus. ([#162](https://github.com/wr/mojito/pull/162))
- Pickers can no longer be covered by an app's own pop-up windows. ([#155](https://github.com/wr/mojito/pull/155))

## v1.7.0

## New
- **Replace the system emoji picker:** turn it on and ⌃⌘Space — or a tap of the 🌐 Globe key — opens Mojito's emoji browser instead of the macOS Emoji & Symbols panel. Set it up in onboarding or Settings ▸ General. ([#149](https://github.com/wr/mojito/pull/149))
- **Smoother setup:** onboarding now lets you turn features on or off and pick each trigger up front, and ends on a live field to try a shortcut on the spot. ([#153](https://github.com/wr/mojito/pull/153))
- **New app icon** with a Liquid Glass look for macOS Golden Gate. ([#150](https://github.com/wr/mojito/pull/150))

## v1.6.0

## New
- **Search by keyword:** find emoji by meaning, not just the exact shortcode — `:happy` surfaces 😀, `:meditation` finds 🧘, plus `:zen`, `:laugh`, and the rest. ([#145](https://github.com/wr/mojito/pull/145))

## Fixed
- **Clickable picker:** autocomplete results respond to the mouse now — click a row to insert it, and rows highlight on hover. ([#146](https://github.com/wr/mojito/pull/146))

## v1.5.1

## Fixed
- **Update window:** the "Check for Updates" window now reliably comes to the front instead of opening behind other apps — and no longer bounces the Dock icon. ([#138](https://github.com/wr/mojito/pull/138))

## v1.5.0

## New
- **Customizable triggers:** Pick what fires each feature — emoji, symbols, GIF search, and Quick Access. Keep the defaults (`:emoji:`, `::`, `:::`, `:?`) or set your own, like `::emoji::`. Handy in languages that use `:` a lot, or alongside apps that have their own `:` emoji menu. ([#137](https://github.com/wr/mojito/pull/137))

## Fixed
- **Update prompt:** Mojito now comes to the front when it shows the "update available" window, instead of hiding behind other apps. ([#135](https://github.com/wr/mojito/pull/135))

## v1.4.0

## New
- **Easter-egg sound controls:** new switches in Settings → General let you mute the "easter egg found" chime, mute the sounds easter eggs make, or turn easter eggs off entirely. ([#133](https://github.com/wr/mojito/pull/133))

## Fixed
- **"Convert text arrows" now works on its own:** arrow conversion (`->` → →) can be toggled independently of "Convert emoticons." ([#131](https://github.com/wr/mojito/pull/131))
- Easter-egg polish.

## v1.3.0

## New
- **Top emoji:** your most-used emoji now shows in About even at low usage volume ([#123](https://github.com/wr/mojito/pull/123))
- **Compatibility:** updates for macOS 27 ([#127](https://github.com/wr/mojito/pull/127))

## Fixed
- **Web exclusions:** page URLs are now detected via the AXURL attribute, fixing URL matching in more browsers ([#126](https://github.com/wr/mojito/pull/126))
- **Under the hood:** codebase cleanup and small optimizations ([#128](https://github.com/wr/mojito/pull/128))
- Easter-egg polish ([#129](https://github.com/wr/mojito/pull/129))

## v1.2.3

## Fixed
- **Bug fixes and improvements.**
- Easter-egg polish.

## v1.2.2

## New
- **Anonymous usage stats:** Mojito can now share opt-out, fully anonymous aggregate stats — popular emoji, feature usage, your macOS version — and the whole dataset is public at [mojito.wells.ee/stats](https://mojito.wells.ee/stats). Nothing you type is ever included; turn it off anytime in Settings. ([#103](https://github.com/wr/mojito/pull/103))

## Fixed
- **Easter-egg polish.**

## v1.2.1

## New
- **Text arrows:** type `->`, `<-`, or `<->` and they turn into → ← ↔. ([#93](https://github.com/wr/mojito/pull/93))

## Fixed
- **Update window:** now shows release notes, and "Version history" opens the full changelog. ([#95](https://github.com/wr/mojito/pull/95), [#97](https://github.com/wr/mojito/pull/97))
- Easter-egg polish.

## v1.2.0

**New**

- **Browse all emojis** (#68) — a full grid covering the whole library. Open it from the menu-bar menu, a keyboard shortcut, or from Quick Access, then jump between categories and arrow-key around.
- **Quick Access** — type `:?` to pull up your favorites and most-used emoji. Pin the ones you want under Settings → Quick Access.

**Fixed & improved**

- **Symbols** (#88) — `::` search now reaches every symbol macOS can draw: the £ sign and other currencies, Greek letters (`::lambda`, `::Delta`, `::omega`), fractions (`::half`), Braille, and more.
- The picker now opens on the screen with your cursor on multi-monitor setups (#82).
- GIFs paste as a file, so they animate in Slack, Discord, and other apps (#85).
- Easter-egg fixes.

## v1.1.1

- Fixed an issue where Mojito could accidentally trigger in an excluded app.
- Improved debug logs.

## v1.1.0

**New**

- **Allowlist mode for exclusions** — flip your exclusions into an allowlist so Mojito runs *only* in the apps and sites you pick, instead of everywhere except a blocklist.

Plus various fixes and improvements.

## v1.0.8

- Fixed a full-screen effect that could appear oversized on large / 4K displays.

## v1.0.7

- **About → Copy Debug Info** — an anonymized debug report to make support easier.
- **Symbols** — picker entries force text presentation, and un-renderable glyphs are dropped from the corpus.
- **GIF picker** — faster: search and thumbnail loads share one connection.
- **Fixes**
  - Keystrokes pass through correctly during capture in excluded apps and when there's no picker result.
  - Picker keeps its top padding when scrolled to the top.
- Easter-egg additions and polish.

## v1.0.6

Added easter eggs. Find them.

## v1.0.5

**Fix:** GIF search (`:::`) now actually works in the released app. v1.0.4 shipped without the Giphy API key packaged, so the panel showed "API key required" on every search. The key is now baked into builds.

## v1.0.4

**GIF search.** Type `:::` in any text field to pop a Giphy-backed search panel. Arrow keys + Enter to insert inline. Translated into all 19 locales.

Toggle off (or restrict to non-excluded apps) under **Settings → General** and **Settings → Exclusions**. Privacy detail: when on, your query goes to Giphy.

## v1.0.3

**Now available in 18 more languages** 🌍

Mojito's interface is translated into 18 new locales (full list in the GitHub repo). Translations were LLM-drafted and will improve as native speakers review them — corrections welcome.

Plus a help hint for the macOS 26 menu-bar visibility toggle, and small UI polish.

## v1.0.2

- **Smarter emoji search.** Typing `:eye` now surfaces `:eyes:` and `:eye:` ahead of longer shortcodes containing `eye`. Prefix matches now always rank above mid-string matches, regardless of how often you've used the others.
- **Hide the menu bar icon.** New "Show icon in menu bar" preference in Settings → General. When hidden, reopen Settings by launching Mojito from Finder or Spotlight.
- **Tidied Settings layout.** "Rank frequently used emoji higher" moved into the Emoji section. The menu-bar hint now appears inline below the toggle that triggers it.
- **iMessage no longer excluded by default.** Add it to your exclusions list if you prefer the old behavior.

Plus a little easter-egg polish.

## v1.0.1

Bug fixes and polish.

## v1.0.0

Initial release.
