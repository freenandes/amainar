# Amainar

A small macOS menu bar app for picking up where you left off.

Switching between apps all day makes it easy to lose the thread. Press a shortcut and Amainar shows every open window at once, with how long you spent in each and the last one you were in on each desktop set apart. Click a window to go straight back to it.

Everything stays on your Mac. Amainar makes no network connections.

> **Status:** v0 (working prototype, no AI), in American English only. "Amainar" is a working name.

## What it does

- **Bird's-eye view.** Press the shortcut (default **⌃⌥⌘P**, Control-Option-Command-P) or click the menu bar icon. A full-screen view shows one card per open window, not grouped by app. The header orders them by when each window was opened (newest or oldest first) or by most focus, and can put the windows in focus first. "Opened" means when Amainar first recorded you in the window, so the windows it hasn't recorded since it started come last.
- **Each card shows** a thumbnail of the window, the app's icon and name, its full title, the open document's file name when the app reports one and the title doesn't already show it, and the total focus time since Amainar started.
- **Where you left off stands out.** The window you were last in on each desktop is in focus and shown at full strength; every other window is dimmed, however long you spent in it. With five desktops in use, five cards stand out.
- **Back in one click.** Clicking a card closes the view, brings that app forward and raises that exact window, even on another desktop or minimized. Esc, the shortcut again, or a click on empty space closes the view.
- **Keep a window out.** Each card has a menu (the **…** button on hover, or right-click): **Hide This Window** takes it out of the view until it closes, stops recording it and forgets its focus time; **Always Exclude** *app* adds the app to the "Never recorded" list. While windows are hidden, the view's header says how many (**2 hidden**): click it and choose one to show it again.
- **Every desktop.** Windows on other desktops (Spaces) appear too. The cards of windows on the desktop you're on say **On this desktop**; macOS doesn't let apps name the others.
- **Focus history** is recorded in the background from launch. It pauses while you're idle (5 minutes), asleep, locked or on the screensaver.
- **Privacy by default.** Never recorded or shown: Keychain Access, Passwords and Amainar itself. Add your password manager, private browsers like Tor Browser and any other app to that list, in Settings or from its card: Amainar doesn't guess which apps you use.
- **Private browser windows aren't recognized yet.** They show up and are recorded like any other window. Hide one from its card, or exclude the browser. (Telling them apart by title proved too fragile: every browser words it differently, in every language. Chromium browsers can say which windows are incognito, which Amainar will ask before v1; a browser extension will cover browsers fully in v2.)

## Using it

On first launch, Amainar asks for two permissions and explains why:

| Permission | Why | Without it |
|---|---|---|
| **Accessibility** | To see which window has focus, read window titles and raise a window when you click its card. | Amainar can't work. |
| **Screen Recording** | To draw a thumbnail of each window. Thumbnails are kept in memory only, never saved. | Cards show the app icon instead. |

Screen Recording takes effect after Amainar restarts; the setup window has a **Reopen Amainar** button.

- **Left-click** the menu bar icon to open the view. **Right-click** (or Control-click) it for the menu: Pause, Settings…, Permissions…, Quit.
- **Without Accessibility**, the shortcut, the menu bar icon and opening Amainar again (from Finder or Spotlight) show where to turn it on: the setup window until you've finished setup, **Settings › Privacy** after. With Accessibility on, opening Amainar again shows nothing; use the menu bar icon.
- **Settings** opens from that menu or from the **Settings** button in the view (⌘, while the view is open). **General**: open at login, thumbnails on or off, the shortcut. **Privacy**: permissions, the "Never recorded" list, **Delete History…** and how long history is kept (1 day, 1 week by default, 1 month or forever).
- **Changing the shortcut:** click it and press the new keys; Esc keeps the old one. Apple's standard shortcuts (⌘P, ⌘C, ⌘Space…) and the ones macOS reports as its own are refused. A shortcut that a running app shows in its menus is saved with a warning naming the app, since Amainar's global shortcut wins over it. Apps that aren't running and other utilities' global shortcuts can't be detected.
- macOS shows its screen-recording indicator briefly whenever Amainar captures thumbnails. That happens only when you open the view, never in the background. Turn thumbnails off in Settings to avoid it entirely.

## What's stored, and where

| What | Where | Notes |
|---|---|---|
| Focus history | `~/Library/Application Support/Amainar/focus-log.jsonl` | One line per focus period: app, window title, document, start and end. Kept for a week by default; delete it from Settings › Privacy. |
| Settings | `defaults read dev.amainar.Amainar` | Shortcut, exclusions, thumbnails on/off, history retention, last Settings pane. |
| Thumbnails | Memory only | Gone when Amainar quits. |

Nothing is sent anywhere.

## Building

Requirements: macOS 14 or later, Xcode 16 or later (Swift 6), [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`), and an **Apple Development** signing certificate.

1. Set `DEVELOPMENT_TEAM` in [`project.yml`](project.yml) to your own Apple team ID.
2. Build:

   ```bash
   scripts/build.sh
   ```

3. Open `build/Build/Products/Debug/Amainar.app` and grant the permissions.

Other modes:

```bash
scripts/build.sh --test    # run the unit tests (ad-hoc signed, separate build folder)
scripts/build.sh --adhoc   # compile check only
scripts/build.sh --analyze # clean build, then SwiftLint's analyzer (unused code): before each pull request
scripts/analyzed.sh        # did the analyzer pass on the code as it is now?
scripts/check.sh           # budgets and SwiftLint in a few seconds: before saying something is done
```

[`scripts/check.sh`](scripts/check.sh) keeps Amainar small: budgets for lines of Swift, packages, docs and `swiftlint:disable` comments (they only go down), then SwiftLint ([`.swiftlint.yml`](.swiftlint.yml)) on files, types and functions. `brew install swiftlint`, then `git config core.hooksPath .githooks` once per clone to run it before every commit.

CI stays cheap on GitHub's free plan, where a macOS minute counts as 10 on a private repo. Every pull request that touches code or docs gets `scripts/check.sh` on Linux. The analyzer needs a macOS build, so it runs on your Mac before each pull request (`scripts/build.sh --analyze`; Claude Code runs it, or reminds you), and in CI only weekly on `main` when Swift changed, or on demand from the Actions tab. The details are in [AGENTS.md](AGENTS.md#swiftlint-and-ci-the-analyzer-runs-before-each-pull-request-not-in-ci).

The Xcode project is generated from `project.yml` on every build and isn't in git: change `project.yml`, never `Amainar.xcodeproj`. To work in Xcode, run `xcodegen generate` and open `Amainar.xcodeproj`.

## What's in the repo

```
Amainar/
  App/               app lifecycle, menu bar icon, shortcut, alerts, logging
  ActivityTracker/   background focus recording and the focus log
  WindowCatalog/     which windows exist, via the Accessibility API
  Thumbnails/        ScreenCaptureKit thumbnails and matching them to windows
  OverlayController/ the bird's-eye view: panel, cards, returning to a window
  Components/        rows shared by Settings and onboarding: permissions, shortcut, toggles
  Settings/          settings window (General, Privacy), exclusions, login item
  Onboarding/        the welcome/setup window
  Core/              pure logic (formatting, focus stats, shortcut rules, history retention, window fitting)
  Resources/         Info.plist, entitlements
AmainarTests/        unit tests (Swift Testing), run inside the app
scripts/            build.sh (build and test), check.sh (budgets and SwiftLint)
.swiftlint.yml       size, complexity and naming limits; scripts/check.sh runs them
project.yml          XcodeGen project definition
AGENTS.md            instructions for coding agents
```

### Dependencies

One: [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) by Sindre Sorhus (MIT), for registering the global shortcut and storing it. It's pinned to exactly **2.4.0** because Amainar relies on one of its internal notification names. Its shortcut recorder field isn't used: Amainar has its own ([`ShortcutRows`](Amainar/Components/ShortcutSection.swift)), because the library's field misbehaves on recent macOS. When Amainar is distributed, its MIT license requires shipping the library's copyright notice with the app.

Everything else is Apple's: SwiftUI, AppKit, the Accessibility API, ScreenCaptureKit, ServiceManagement.

## Worth knowing before you change things

- **Always sign with the same identity.** macOS ties the Accessibility and Screen Recording permissions to the app's signature. An ad-hoc build (or a different team) is a "new app", and the permissions you granted stop applying. `scripts/build.sh --test` and `--adhoc` build into `build/adhoc/` so they never replace the signed app, and take that copy back out of macOS's list of apps afterwards, so macOS never opens it in place of the signed one.
- **The signed build can't be borrowed.** It has the hardened runtime and no `get-task-allow`, so no other process can load its own code into Amainar or attach to it as a debugger and then act with Amainar's permissions. The cost: a debugger can't attach to it either.
- **No App Sandbox.** The Accessibility API doesn't work in the sandbox, so Amainar can't go on the Mac App Store. It's meant to be distributed directly, notarized.
- **No private APIs.** Window matching between Accessibility and ScreenCaptureKit uses process, position, size and title only, never `_AXUIElementGetWindow` or similar.
- **Accessibility only sees the current desktop.** Amainar remembers windows as you visit desktops. For desktops you haven't visited since launch it lists windows through ScreenCaptureKit. A window hidden from its card while only ScreenCaptureKit saw it stays hidden once you visit its desktop: the first Accessibility window that matches it there takes over.
- **The global shortcut is a standard macOS hotkey.** Amainar never reads your typing (no keyboard event tap). Consequences: keys that macOS or another app already uses never reach Amainar, and "secure keyboard input" (password fields, a stuck login window) blocks hotkeys for every app. Amainar warns about the latter in its menu.
- **macOS may refuse to bring a menu bar app forward.** Since macOS 14, activating an app is only a request. Amainar's windows are ordered to the front regardless ([`Foreground`](Amainar/App/Foreground.swift)), and the bird's-eye view is a non-activating panel, like Spotlight.
- **Thumbnails trigger the screen-recording indicator**, so Amainar captures only when the view opens, and never writes them to disk.
- **Diagnostics** go to the unified log: `/usr/bin/log show --last 10m --predicate 'subsystem == "dev.amainar.Amainar"'`. They never include what you type or window titles. (In zsh, plain `log` is a shell builtin; use `/usr/bin/log`.)
- **Tests run inside the app** and share its settings domain, so tests that store anything use their own keys and clean up. Some tests drive real windows with simulated keypresses.

## Contributing

1. Read [AGENTS.md](AGENTS.md) for the conventions: it's written for coding agents but applies to people too.
2. Work on one version at a time (see the roadmap); don't add code for later versions ahead of time.
3. Never commit to `main`: work on a branch and open a pull request, so `main` always works and any change can be undone by reverting its merge. (GitHub only enforces branch protection on private repos on paid plans, so this is a convention.)
4. Before you open the pull request: `scripts/check.sh`, `scripts/build.sh --test` and `scripts/build.sh --analyze` pass, `scripts/build.sh` builds cleanly, and you've tried the change in the running app.
5. Add unit tests for pure logic (sorting, focus time, exclusions, parsing). Put that logic in `Core/` or keep it free of UI so it's testable.
6. Keep the privacy rules: nothing leaves the Mac, no new network access without an explicit decision, no persisted screen text.
7. Code, identifiers and commit messages in English. Commit messages: a short imperative subject, then why.

## Roadmap

Planned work is tracked in the [Amainar roadmap](https://github.com/users/freenandes/projects/2/views/1). In short:

- **v0** (now): menu bar, shortcut, focus logging, bird's-eye view with thumbnails, click to return, exclusions, hiding a window or excluding its app from its card. No AI.
- **Before v1:** recognize incognito windows in Chromium browsers (Chrome, Edge, Brave and others) by asking the browser, and keep them out.
- **v1:** text recognition on each thumbnail plus an on-device model (Apple Foundation Models, macOS 26) writes one plain sentence per window ("You were adjusting the pricing section"), loaded progressively.
- **v2:** per-app detail: browsers handled fully by a browser extension (tabs, tab groups, private windows), Claude Code sessions, Mail, VS Code; more detail when a card is expanded.
- **v3:** a short narrative of the session and a suggested next step.

## License

[MIT](LICENSE).
