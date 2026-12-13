# AGENTS.md

Instructions for coding agents working on Pausa. For what the app does, how to build it and the
gotchas worth knowing, read [README.md](README.md) first; this file adds the rules and the context
an agent needs. `CLAUDE.md` only points here: keep agent instructions in this file.

## Language

Reply in the language the user writes in. Code, identifiers, comments and commit messages in English.

The app is American English only for now: UI text, docs and comments use American spelling (minimize,
recognize, color), and there is no localization.

## Product principles

Pausa is a minimalist menu bar app for people who lose focus through constant context switching:
pause, see every open window with what you were doing there, go back.

- **Cover every app from day one**, even if what Pausa says about it is rudimentary. Precision comes later.
- **Progressive detail:** each card shows the basics at once and gets richer as more arrives.
- **Plain language:** "You were adjusting the pricing section", not technical metadata.
- **Show where you left off:** the window you were last in on each desktop stays at full strength; the others are de-emphasized, however long you spent in them.
- **Everything stays local.** No data leaves the Mac. No network access unless the user explicitly decides otherwise.
- **Trust is the product:** default exclusions and clear control over what gets recorded.

## Hard rules

- No private APIs (e.g. `_AXUIElementGetWindow`). Match Accessibility windows to `SCWindow`s by pid + frame + title + on-screen state.
- No keyboard event tap for the shortcut: reading every keystroke conflicts with "trust is the product". The shortcut is a Carbon hotkey via KeyboardShortcuts.
- Never log keystrokes, window titles or screen content. Diagnostics use `Log` (`os.Logger`, subsystem `dev.pausa.Pausa`) at `.notice`; `.info` is dropped within minutes.
- Never persist thumbnails or (from v1) recognized screen text; store only the generated summary.
- Excluded by default: password managers, Tor Browser and Mullvad Browser (every window is private), Pausa itself. Exclusions are editable by bundle id. "Delete All History" stays reachable (it lives in Settings).
- Private windows of other browsers aren't recognized in v0, and that's documented: don't bring back matching window titles (too fragile across browsers and languages). Each card can hide its window (not shown, captured or recorded until it closes or is shown again from the view's header; its history goes when the view closes) or exclude its app.
- Always sign with the same Apple Development identity (see `project.yml`); ad-hoc signing makes macOS forget the permissions.
- Keep the hardened runtime on in every configuration, and `get-task-allow` out of the signed build (`scripts/build.sh`): otherwise any process can inject code into Pausa and use its Accessibility and Screen Recording permissions.
- Set the Accessibility timeout on the system-wide element (`AX.limitWaitingForHungApps()`); a timeout set on an app element doesn't cover its windows.
- Must work for any user: never depend on tools like Karabiner.

## Architecture (as built, v0)

- **App/**: `AppDelegate` wires everything. `StatusItemController` (left-click pauses, right-click menu), `Shortcuts` (default ⌃⌥⌘P), `Foreground` (orders windows front even when macOS declines activation), `Confirmation` (destructive alerts as sheets: Cancel default, Esc cancels), `SecureInput`, `Log`.
- **ActivityTracker/**: `NSWorkspace` app activation + `AXObserver` (focused window, main window, title) on the frontmost app + 2 s poll. Ends a focus period on idle (5 min), sleep, lock, screensaver and while the view is open. Appends JSON Lines to `~/Library/Application Support/Pausa/focus-log.jsonl` (actor `FocusLogStore`). Keeps the windows in focus, one per desktop (`WindowsInFocus`): AX lists only the desktop on screen, so a window it lists on the same display shares the new window's desktop.
- **WindowCatalog/**: AX only sees the current desktop, so `WindowRegistry` remembers AX elements as desktops are visited; windows on unvisited desktops come from ScreenCaptureKit only. `WindowRegistry` also holds the windows hidden from their card: by AX element, or by `CGWindowID` until AX first sees them (then the matching on-screen AX window takes over).
- **ThumbnailService/**: `SCShareableContent` + `SCScreenshotManager` with `SCContentFilter(desktopIndependentWindow:)`, only while the view opens (every capture shows the recording indicator). `WindowMatcher` pairs windows; hidden windows take part as decoys so their picture can't go to another window. In-memory cache only.
- **OverlayController/**: borderless full-screen non-activating `NSPanel` on all Spaces (like Spotlight); grid of cards ordered by the header's choice (recently opened, most focus, first opened, where "opened" is the first focus Pausa recorded; `WindowOrder`, remembered in `SettingsStore`) with an optional "Currently in focus first"; only the windows in focus are at full strength; each card has a menu (hover button or right-click): Hide This Window, Always Exclude *app*; the header's "N hidden" menu shows hidden windows again; Esc, the shortcut or empty-space click closes; `WindowActivator` unminimizes, raises (`AXRaise`) and activates.
- **Settings/**: grouped SwiftUI form in a window capped to its screen (`WindowFit`) that scrolls; `ShortcutField` replaces KeyboardShortcuts' recorder (buggy on recent macOS); `ExclusionList`, `SettingsStore` (UserDefaults), `LoginItem` (`SMAppService`).
- **Onboarding/**: Accessibility and Screen Recording, each with a plain reason; shortcut field.
- **Core/**: pure, unit-tested logic (focus stats, formatting, shortcut parsing/text, window fitting).

## Roadmap

One version at a time; don't write code for later versions ahead of time.

- **v0 (current):** menu bar, global shortcut, focus logging, grid ordered by when windows were opened or by focus, the last window you were in on each desktop at full strength, each card showing thumbnail, app icon and name, full title, file name and focus time; click to return; exclusions; hide a window or exclude its app from its card. Private browser windows aren't recognized (documented). No AI.
- **Before v1:** recognize incognito windows in Chromium browsers by asking each window's `mode` through AppleScript (needs the Automation permission), and keep them out like hidden windows.
- **v1:** OCR of each thumbnail (Vision `VNRecognizeTextRequest`) → on-device model (Foundation Models, gated with `if #available(macOS 26, *)`) → one sentence per card, appearing when ready.
- **v2:** per-app adapters behind a common `WindowAdapter` interface: browsers, handled fully by the browser extension (tabs, tab groups, private windows), Claude Code sessions (transcripts in `~/.claude/projects/`), Mail, VS Code; more detail on an expanded card.
- **v3:** session narrative at the top of the view ("You compared 3 suppliers and started the email") with a suggested next step.

Storage moves from JSON Lines to SQLite (GRDB) once the log outgrows it.

## Stack

Swift 6 (strict concurrency), SwiftUI + AppKit where needed (panel, menu bar, windows). Minimum macOS 14.
XcodeGen (`project.yml`; the `.xcodeproj` is generated and git-ignored). `LSUIElement` (no Dock icon).
Not sandboxed (Accessibility), distributed outside the App Store, notarized. One dependency:
KeyboardShortcuts, pinned to 2.4.0; keep it unless the user decides otherwise.

## Workflow

- After every change: `scripts/build.sh --test` (all tests pass), then `scripts/build.sh` (signed build). Fix errors before reporting done.
- To try a build: quit only the running Pausa (find its pid with `pgrep -f 'build/Build/Products/Debug/Pausa.app'`), then `open build/Build/Products/Debug/Pausa.app`. Never kill other processes.
- When a step needs the user (granting permissions, pressing the shortcut, checking something on screen), stop and say exactly what to do.
- Commit or push only when the user asks.

### Every change goes through a pull request

Never commit to `main`. `main` must always build and work, so every change stays easy to review, and to undo
by reverting one merge. GitHub can't enforce this on a private repo on the free plan, so it's on you:

1. Start from an up-to-date `main` on a new branch: `git switch main && git pull && git switch -c <type>/<short-name>`
   (types: `feat`, `fix`, `docs`, `refactor`, `test`, `chore`).
2. Commit there, push the branch, and open a pull request with `gh pr create`: what changed, why, and how it was tested
   (tests, signed build, what the user checked on screen).
3. Don't merge it yourself. The user reviews and merges.
- Write unit tests for pure logic. UI behavior can be tested inside the app with real windows and `NSApp.postEvent` key events (synthetic mouse clicks don't hit-test reliably).

## Agent gotchas

- Tests run inside the app and share its UserDefaults domain (`dev.pausa.Pausa`): use test-only keys or a `UserDefaults(suiteName:)`, and clean up. Never touch the user's `KeyboardShortcuts_togglePause`.
- Inside `NSAlert.runModal` an awaiting test task may not resume for a long time (once 86 s). Queue simulated events before a modal starts, or test sheets with async waits instead.
- Read logs with `/usr/bin/log show --predicate 'subsystem == "dev.pausa.Pausa"'`; in zsh, `log` is a builtin.
- The signed build can sit waiting on a macOS keychain prompt for the signing key; run it in the background and tell the user if it doesn't finish.
- Computer-use tools can't target Pausa (it isn't an installed app); verify in tests and logs, then ask the user to check on screen.
