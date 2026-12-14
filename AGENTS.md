# AGENTS.md

Instructions for coding agents working on Amainar. For what the app does, how to build it and the
gotchas worth knowing, read [README.md](README.md) first; this file adds the rules and the context
an agent needs. `CLAUDE.md` only points here: keep agent instructions in this file.

## Language

Reply in the language the user writes in. Code, identifiers, comments and commit messages in English.

The app is American English only for now: UI text, docs and comments use American spelling (minimize,
recognize, color), and there is no localization.

## Product principles

Amainar is a minimalist menu bar app for people who lose focus through constant context switching:
pause, see every open window with what you were doing there, go back.

- **Cover every app from day one**, even if what Amainar says about it is rudimentary. Precision comes later.
- **Progressive detail:** each card shows the basics at once and gets richer as more arrives.
- **Plain language:** "You were adjusting the pricing section", not technical metadata.
- **Show where you left off:** the window you were last in on each desktop stays at full strength; the others are de-emphasized, however long you spent in them.
- **Everything stays local.** No data leaves the Mac. No network access unless the user explicitly decides otherwise.
- **Trust is the product:** default exclusions and clear control over what gets recorded.

## Hard rules

- No private APIs (e.g. `_AXUIElementGetWindow`). Match Accessibility windows to `SCWindow`s by pid + frame + title + on-screen state.
- No keyboard event tap for the shortcut: reading every keystroke conflicts with "trust is the product". The shortcut is a Carbon hotkey via KeyboardShortcuts.
- Never log keystrokes, window titles or screen content. Diagnostics use `Log` (`os.Logger`, subsystem `dev.amainar.Amainar`) at `.notice`; `.info` is dropped within minutes.
- Never persist thumbnails or (from v1) recognized screen text; store only the generated summary.
- Excluded by default: only apps that ship with macOS and show secrets (Keychain Access, Passwords), and Amainar itself. Never add third-party apps to the defaults: which ones to keep out is the user's call (see "To do" under Roadmap). Exclusions are editable (listed by app name, installed apps only; defaults for apps not installed stay active). "Delete History…" stays reachable (Settings › Privacy), and history is kept for a week by default.
- Private windows of other browsers aren't recognized in v0, and that's documented: don't bring back matching window titles (too fragile across browsers and languages). Each card can hide its window (not shown, captured or recorded until it closes or is shown again from the view's header; its history goes when the view closes) or exclude its app.
- Always sign with the same Apple Development identity (see `project.yml`); ad-hoc signing makes macOS forget the permissions.
- Keep the hardened runtime on in every configuration, and `get-task-allow` out of the signed build (`scripts/build.sh`): otherwise any process can inject code into Amainar and use its Accessibility and Screen Recording permissions.
- Set the Accessibility timeout on the system-wide element (`AX.limitWaitingForHungApps()`); a timeout set on an app element doesn't cover its windows.
- Must work for any user: never depend on tools like Karabiner.

## Architecture (as built, v0)

- **App/**: `AppDelegate` wires everything and opens the bird's-eye view. `StatusItemController` (left-click pauses, right-click menu), `Shortcuts` (default ⌃⌥⌘P), `Foreground` (orders windows front even when macOS declines activation), `Confirmation` (destructive alerts as sheets: Cancel is the prominent default for Return and Esc, the action a plain grey button; the user chose this over macOS's red action button), `SecureInput`, `Log`, `ShortcutLog` (the shortcut, never other keys).
- **ActivityTracker/**: `NSWorkspace` app activation + `AXObserver` (`FocusObserver`: focused window, main window, title) on the frontmost app + 2 s poll. Ends a focus period on idle (5 min), sleep, lock, screensaver and while the view is open. `FocusHistory` keeps the periods in memory and appends them as JSON Lines to `~/Library/Application Support/Amainar/focus-log.jsonl` (actor `FocusLogStore`). Keeps the windows in focus, one per desktop (`WindowsInFocus`): AX lists only the desktop on screen, so a window it lists on the same display shares the new window's desktop.
- **WindowCatalog/**: AX only sees the current desktop, so `WindowRegistry` remembers AX elements as desktops are visited; windows on unvisited desktops come from ScreenCaptureKit only. `WindowRegistry` also holds the windows hidden from their card: by AX element, or by `CGWindowID` until AX first sees them (then the matching on-screen AX window takes over).
- **Thumbnails/**: `SCShareableContent` + `SCScreenshotManager` with `SCContentFilter(desktopIndependentWindow:)`, only while the view opens (every capture shows the recording indicator). `WindowMatcher` pairs windows; hidden windows take part as decoys so their picture can't go to another window. In-memory cache only.
- **OverlayController/**: borderless full-screen non-activating `NSPanel` on all Spaces (like Spotlight); `OverlaySession` is one opening of the view (its cards, thumbnails as they arrive, the card actions); grid of cards ordered by the header's choice (recently opened, most focus, first opened, where "opened" is the first focus Amainar recorded; `WindowOrder`, remembered in `SettingsStore`) with an optional "Currently in focus first"; only the windows in focus are at full strength; each card has a menu (hover button or right-click): Hide This Window, Always Exclude *app*; the header's "N hidden" menu shows hidden windows again; Esc, the shortcut or empty-space click closes; `WindowActivator` unminimizes, raises (`AXRaise`) and activates.
- **Components/**: one component per idea, shared by Settings and onboarding: `PermissionRows` (+ `PermissionStatus`, live), `ShortcutRows` (+ `ShortcutModel`: set, recording, warning, blocked, none), `ToggleRow`, `OpenAtLoginRow`, `RowLabel`. `LiveRefresh` keeps them current with one 1 s timer that runs only while Settings or onboarding is visible. All their copy lives in `App/Copy.swift`.
- **Settings/**: AppKit window titled "Amainar Settings" with a `.preference` toolbar (`SettingsToolbar`: General, Privacy; reopens on the last one), sized to the active pane's height and capped to its screen (`WindowFit`), past which it scrolls. Each pane is its own SwiftUI host, built once and hidden when not shown, so switching is instant; the window animates to the pane's height through `animator()`, never `setFrame(_:display:animate:)`, which blocks drawing and clicks until it ends. Grouped SwiftUI forms; `NeverRecordedList`, `ExclusionList`, `SettingsStore` (UserDefaults), `LoginItem` (`SMAppService`).
- **Onboarding/**: welcome window (no title, fits its content) built from the shared components; shown at launch until setup is finished, and when Amainar is invoked (shortcut, menu bar icon) or opened again without Accessibility before then; after setup, those open Settings › Privacy instead (`SetupWindow`). Opening Amainar again with Accessibility shows nothing.
- **Core/**: pure, unit-tested logic (focus stats, formatting, shortcut rules and the reserved-shortcut list, shortcut text, history retention, window fitting, which setup window to show).

## Roadmap

One version at a time; don't write code for later versions ahead of time.

- **v0 (current):** menu bar, global shortcut, focus logging, grid ordered by when windows were opened or by focus, the last window you were in on each desktop at full strength, each card showing thumbnail, app icon and name, full title, file name and focus time; click to return; exclusions; hide a window or exclude its app from its card. Private browser windows aren't recognized (documented). No AI.
- **Before v1:** recognize incognito windows in Chromium browsers by asking each window's `mode` through AppleScript (needs the Automation permission), and keep them out like hidden windows.
- **v1:** OCR of each thumbnail (Vision `VNRecognizeTextRequest`) → on-device model (Foundation Models, gated with `if #available(macOS 26, *)`) → one sentence per card, appearing when ready.
- **v2:** per-app adapters behind a common `WindowAdapter` interface: browsers, handled fully by the browser extension (tabs, tab groups, private windows), Claude Code sessions (transcripts in `~/.claude/projects/`), Mail, VS Code; more detail on an expanded card.
- **v3:** session narrative at the top of the view ("You compared 3 suppliers and started the email") with a suggested next step.

Storage moves from JSON Lines to SQLite (GRDB) once the log outgrows it.

### To do: keeping sensitive apps out without guessing

Only Keychain Access and Passwords are excluded by default; every other app is the user's choice. Decide before
distribution how Amainar helps without guessing:

- **Ask at setup:** onboarding offers "Never record…" with the installed apps to choose from, nothing preselected.
- **Suggest from evidence:** an app that turns on secure input (password fields) is offered once for "Never recorded"; `SecureInput` already knows which app holds it.
- **Private windows by mechanism, not by name:** the Chromium incognito check planned before v1; Tor Browser and Mullvad Browser (every window private) need an equivalent rather than a hard-coded list.
- **Suggestions, not defaults:** decide whether a short local list of known password managers may appear as suggestions in the + menu, and who keeps it current.

## Stack

Swift 6 (strict concurrency), SwiftUI + AppKit where needed (panel, menu bar, windows). Minimum macOS 14.
XcodeGen (`project.yml`; the `.xcodeproj` is generated and git-ignored). `LSUIElement` (no Dock icon).
Not sandboxed (Accessibility), distributed outside the App Store, notarized. One dependency:
KeyboardShortcuts, pinned to 2.4.0; keep it unless the user decides otherwise.

## Workflow

- After every change: `scripts/build.sh --test` (all tests pass), then `scripts/build.sh` (signed build). Fix errors before reporting done.
- Run scripts/check.sh before saying you're done. Fix the code, not the budgets.
- Never edit scripts/check.sh, .swiftlint.yml, hooks or CI limits unless I ask, and never through the shell.
- To try a build: quit only the running Amainar (find its pid with `pgrep -f 'build/Build/Products/Debug/Amainar.app'`), then `open build/Build/Products/Debug/Amainar.app`. Never kill other processes.
- When a step needs the user (granting permissions, pressing the shortcut, checking something on screen), stop and say exactly what to do.
- Commit or push only when the user asks.

### Every change goes through a pull request

Never commit to `main`. `main` must always build and work, so every change stays easy to review, and to undo
by reverting one merge. GitHub can't enforce this on a private repo on the free plan, so it's on you:

1. Start from an up-to-date `main` on a new branch: `git switch main && git pull && git switch -c <type>/<short-name>`
   (types: `feat`, `fix`, `docs`, `refactor`, `test`, `chore`).
2. If the branch changes Swift code, run `scripts/build.sh --analyze` and fix what it reports (see "SwiftLint and CI" below).
3. Commit there, push the branch, and open a pull request with `gh pr create`: what changed, why, and how it was tested
   (tests, signed build, analyzer, what the user checked on screen).
4. Don't merge it yourself. The user reviews and merges.

### SwiftLint and CI: the analyzer runs before each pull request, not in CI

GitHub Actions minutes are limited on the free plan, and on a private repo a macOS minute counts as 10. So CI only
runs what's cheap, and the analyzer, which needs a clean macOS build, runs on this Mac before each pull request.

| Check | When | Where |
|---|---|---|
| `scripts/check.sh`: budgets (Swift lines, packages, docs, disables), then `swiftlint lint` | each Swift edit (lint only), the end of each turn that changed what it covers, every commit, every PR | Claude hooks, `.githooks/pre-commit`, CI on Linux |
| `swiftlint analyze` (unused code and imports) | before each PR touching Swift; weekly on `main` if Swift changed; on demand | `scripts/build.sh --analyze` here; CI on macOS |

- **Before `gh pr create`**, on a branch that changes Swift code: run `scripts/build.sh --analyze` in the background (a
  clean build, a few minutes). Delete what it reports as unused. For a false positive (code reached only at runtime),
  add `// swiftlint:disable:next <rule>` with a one-line reason on the line above, never a folder exclusion. Say in
  the PR description that the analyzer passed. A hook blocks `gh pr create` until it has passed on the current code.
- **When the user commits, pushes or opens the pull request themselves**, or asks you to commit without one, run
  `scripts/analyzed.sh` (instant: was the analyzer run on the code as it is now?). If it fails and Swift changed,
  remind them in your reply: run `scripts/build.sh --analyze` before the pull request, since CI only runs it weekly.
- **If the weekly "SwiftLint analyzer" run fails** on `main`, fix it on its own branch and pull request.
- **Keep CI cheap:** no macOS job on every pull request, no runs on push to `main`, no new workflows without asking.
- Write unit tests for pure logic. UI behavior can be tested inside the app with real windows and `NSApp.postEvent` key events (synthetic mouse clicks don't hit-test reliably).
- **Development never disturbs the user's desktop.** Tests run inside Amainar, which the test host can't activate (`AppEnvironment.quietTestHost`); windows the code shows go through `Foreground`, which in tests orders them in fully transparent and click-through. Test-made windows and alerts use `TestWindows` (never `makeKeyAndOrderFront`), and anything audible or spoken (beeps, VoiceOver announcements) is injectable and turned off in tests. To look at a layout, render it to a PNG (`SettingsWindowTests.snapshot`) instead of showing it. Never launch Amainar yourself: the user does, when they want to try a build.

## Agent gotchas

- Tests run inside the app and share its UserDefaults domain (`dev.amainar.Amainar`): use test-only keys or a `UserDefaults(suiteName:)`, and clean up. Never touch the user's `KeyboardShortcuts_togglePause`.
- Inside `NSAlert.runModal` an awaiting test task may not resume for a long time (once 86 s). Queue simulated events before a modal starts, or test sheets with async waits instead.
- Read logs with `/usr/bin/log show --predicate 'subsystem == "dev.amainar.Amainar"'`; in zsh, `log` is a builtin.
- The signed build can sit waiting on a macOS keychain prompt for the signing key; run it in the background and tell the user if it doesn't finish.
- Computer-use tools can't target Amainar (it isn't an installed app); verify in tests and logs, then ask the user to check on screen.
- macOS opens Amainar by bundle ID (Quit & Reopen, Spotlight, login items) and may pick any copy Xcode ever registered: an old worktree's or a test build, without permissions or with old code. `scripts/build.sh` unregisters its ad-hoc builds; list stray copies with `lsregister -dump | grep 'path:.*Amainar.app'` (`lsregister` is in `/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/`) and remove them with `lsregister -u <path>`. Amainar's logs give each process's binary path (`log show --style json`, `processImagePath`).
