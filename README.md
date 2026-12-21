# Amainar

A small macOS menu bar app for picking up where you left off. Amainar is Portuguese sailing lingo for putting the sails down, meaning, to calm down and pay attention to your surroundings.

Switching between apps all day makes it easy to lose the thread. The objective is for this app to help you take a break and focus on your pause and return back to work with a controlled view of what you need to get back to. Press a shortcut and Amainar shows every open window at once, with how long you spent in each and the last one you were in on each desktop set apart. Click a window to go straight back to it.

Amainar was built, mostly, with AI code gen. tools and reviewed by humans. As long as I'm the owner of the repo, the effort will be to minimize slop as much as possible and produce a clean architecture and design. If you're an expert in Swift, and like the concept or even use the app out of need, I kindly ask for your contribution to help point this project to the right direction, however minimal that contribution may be — thank you.

Everything stays on your Mac. Amainar makes no network connections.

**No download yet:** the first notarized release comes with v0.1 ([#19](https://github.com/freenandes/amainar/issues/19)). Until then, [build it from source](#building).

## What it does

- **Bird's-eye view.** Press the shortcut (default **⌃⌥⌘P**) or click the menu bar icon. A full-screen view shows one card per open window.
- **Each card shows** a thumbnail of the window, the app's icon and name, its full title, the open document's file name when the app reports one and the title doesn't already show it, and the total focus time since Amainar started.
- **Where you left off stands out.** The window you were last in on each desktop is in focus and shown at full strength; every other window is dimmed, however long you spent in it. E.g., with five desktops in use, five cards stand out.
- **Back in one click.** Clicking a card closes the view, brings that app forward and raises that exact window, even on another desktop or minimized. Esc, the chosen open/close shortcut, or a click on the empty space closes the view.
- **Keep a window out.** Each card has a menu (the **…** button on hover, or right-click): **Hide This Window** takes it out of the view until it closes, stops recording it and forgets its focus time; **Always Exclude** *app* adds the app to the "Never recorded" list. While windows are hidden, the view's header says how many (**2 hidden**): click it and choose one to show it again.
- **Every desktop.** Windows on other desktops (Spaces) appear too. The cards of windows on the desktop you're on say **On this desktop**.
- **Focus history** is recorded in the background from launch. It pauses while you're idle (5 minutes), asleep, locked or on the screensaver.
- **Privacy by default.** Never recorded or shown: Keychain Access, Passwords and Amainar itself. Add your password manager, private browsers like Tor Browser and any other app to that list, in Settings or from its card. **Amainar doesn't guess which private apps you use.**
- **Incognito windows are left out** in Chrome, Edge, Brave and other Chromium browsers: Amainar asks the browser (Automation permission), never guesses from titles. Safari and Firefox don't say which windows are private: hide one from its card, or exclude the browser.

## Using it

On first launch, Amainar asks for two permissions and explains why:

| Permission | Why | Without it |
|---|---|---|
| **Accessibility** | To see which window has focus, read window titles and raise a window when you click its card. | Amainar can't work. |
| **Screen Recording** | To draw a thumbnail of each window. Thumbnails are kept in memory only, never saved. | Cards show the app icon instead. |

Screen Recording takes effect after Amainar restarts; the setup window has a **Reopen Amainar** button.

- **Left-click** the menu bar icon to open the view. **Right-click** (or Control-click) it for the context menu.
- **Without Accessibility**, the shortcut, the menu bar icon and opening Amainar again (from Finder or Spotlight) show where to turn it on: the setup window until you've finished setup, and in **Settings › Privacy** after. With Accessibility on, opening Amainar again shows no permission prompts.
- **Settings** opens from that top bar icon menu or from the **Settings** button in the view. **General**: open at login, thumbnails on or off, the keyboard shortcut. **Privacy**: permissions, the "Never recorded" list, the **Delete History…** and how long history is kept. **About**: the version, how to use Amainar, and links to report a bug or contribute.
- **Changing the shortcut:** click it and press the new keys; Esc keeps the old one. Apple's standard shortcuts (⌘P, ⌘C, ⌘Space…) and the ones macOS reports as its own are refused. A shortcut that a running app shows in its menus is saved with a warning naming the app, since Amainar's global shortcut wins over it. Apps that aren't running and other utilities' global shortcuts can't be detected.
- macOS shows its screen-recording indicator briefly whenever Amainar captures thumbnails. That happens only when you open the view, never in the background. Turn thumbnails off in Settings to avoid it entirely.

## What's stored, and where

| What | Where | Notes |
|---|---|---|
| Focus history | `~/Library/Application Support/Amainar/focus-log.jsonl` | One line per focus period: the app's bundle ID, an ID for the window that's new at each launch, start and end. Never window titles, file names or paths. Kept for a week by default; delete it from Settings › Privacy. |
| Settings | `defaults read dev.amainar.Amainar` | Shortcut, exclusions, thumbnails on/off, history retention, last Settings pane. |
| Thumbnails | Memory only | Gone when Amainar quits. |

Nothing is sent anywhere.

## Building

Requirements: macOS 14 or later, Xcode 16 or later (Swift 6), [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`), Xcode's Metal Toolchain for the overlay's sea shader (`xcodebuild -downloadComponent MetalToolchain`), and an **Apple Development** signing certificate.

1. Put your Apple team ID (Xcode › Settings › Accounts, or the `OU` of your Apple Development certificate) in `Local.xcconfig`, which git ignores:

   ```bash
   echo 'DEVELOPMENT_TEAM = YOURTEAMID' > Local.xcconfig
   ```
2. Build:

   ```bash
   scripts/build.sh
   ```

3. Open `build/Build/Products/Debug/Amainar.app` and grant the permissions.

To review the welcome window after setup, quit Amainar and open it with an argument that lasts for that launch only, so your setup stays finished:

```bash
open build/Build/Products/Debug/Amainar.app --args -hasCompletedOnboarding NO
```

Other modes:

```bash
scripts/build.sh --test    # run the unit tests (ad-hoc signed, separate build folder)
scripts/build.sh --adhoc   # compile check only
scripts/build.sh --analyze # clean build that fails on warnings, then SwiftLint's analyzer (unused code): before each pull request
scripts/analyzed.sh        # did the analyzer pass on the code as it is now?
scripts/check.sh           # budgets and SwiftLint in a few seconds: before saying something is done
```

[`scripts/check.sh`](scripts/check.sh) keeps Amainar small: budgets for lines of Swift, packages, docs and `swiftlint:disable` comments (they only go down), a grep for network access and anything that weakens the hardened runtime, then SwiftLint ([`.swiftlint.yml`](.swiftlint.yml)) on files, types and functions. `brew install swiftlint`, then `git config core.hooksPath .githooks` once per clone to run it before every commit.

CI stays fast: every pull request gets `scripts/check.sh` on Linux, then [jscpd](https://github.com/kucherenko/jscpd), which fails on any duplicated block of 50+ tokens in `Amainar/`, in about a minute. The analyzer needs a clean macOS build, which takes a few minutes, so it runs on your Mac before each pull request (`scripts/build.sh --analyze`; Claude Code runs it, or reminds you), and in CI only weekly on `main` when Swift changed, or on demand from the Actions tab. The details are in [AGENTS.md](AGENTS.md#git-and-ci).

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
Signing.xcconfig     signs with the team in your git-ignored Local.xcconfig
AGENTS.md            instructions for coding agents
```

### Dependencies

None: only Apple's frameworks. SwiftUI, AppKit, the Accessibility API, ScreenCaptureKit, ServiceManagement, and Carbon's `RegisterEventHotKey` for the global shortcut ([`GlobalShortcut`](Amainar/App/Shortcuts.swift)).

## Worth knowing before you change things

- **Always sign with the same identity.** macOS ties the Accessibility and Screen Recording permissions to the app's signature. An ad-hoc build (or a different team) is a "new app", and the permissions you granted stop applying. `scripts/build.sh --test` and `--adhoc` build into `build/adhoc/` so they never replace the signed app, and take that copy back out of macOS's list of apps afterwards, so macOS never opens it in place of the signed one.
- **The signed build can't be borrowed.** It has the hardened runtime and no `get-task-allow`, so no other process can load its own code into Amainar or attach to it as a debugger and then act with Amainar's permissions. The cost: a debugger can't attach to it either.
- **No App Sandbox.** The Accessibility API doesn't work in the sandbox, so Amainar can't go on the Mac App Store. It's meant to be distributed directly, notarized.
- **No private APIs.** Window matching between Accessibility and ScreenCaptureKit uses process, position, size and title only, never `_AXUIElementGetWindow` or similar.
- **Accessibility only sees the current desktop.** Amainar remembers windows as you visit desktops. For desktops you haven't visited since launch it lists windows through ScreenCaptureKit. A window hidden from its card while only ScreenCaptureKit saw it stays hidden once you visit its desktop: the first Accessibility window that matches it there takes over.
- **The global shortcut is a standard macOS hotkey.** Amainar never reads your typing (no keyboard event tap). Consequences: keys that macOS or another app already uses never reach Amainar, and "secure keyboard input" (password fields, a stuck login window) blocks hotkeys for every app. Amainar warns about the latter in its menu.
- **macOS may refuse to bring a menu bar app forward.** Since macOS 14, activating an app is only a request. Amainar's windows are ordered to the front regardless ([`Foreground`](Amainar/App/Foreground.swift)), and the bird's-eye view is a non-activating panel, like Spotlight.
- **Thumbnails capturing triggers the screen-recording indicator**, so Amainar captures only when the view opens, and never writes them to disk.
- **Diagnostics** go to the unified log: `/usr/bin/log show --last 10m --predicate 'subsystem == "dev.amainar.Amainar"'`. They never include what you type or window titles. (In zsh, plain `log` is a shell builtin; use `/usr/bin/log`.)
- **Tests run inside the app** and share its settings domain, so tests that store anything use their own keys and clean up. Some tests drive real windows with simulated keypresses.

## Contributing

1. Read [AGENTS.md](AGENTS.md) for the conventions: it's written for coding agents but applies to people too.
2. Work on one version at a time (see the roadmap); don't add code for later versions ahead of time.
3. Never commit to `main`: work on a branch and open a pull request, so `main` always works and any change can be undone by reverting its merge. A ruleset on `main` enforces it: changes land only through a pull request, and force pushes and deletion are blocked.
4. Before you open the pull request: `scripts/check.sh`, `scripts/build.sh --test` and `scripts/build.sh --analyze` pass, `scripts/build.sh` builds cleanly, and you've tried the change in the running app.
5. Add unit tests for pure logic (sorting, focus time, exclusions, parsing). Put that logic in `Core/` or keep it free of UI so it's testable.
6. Keep the privacy rules: nothing leaves the Mac, no new network access without an explicit decision, no persisted screen text.
7. Code, identifiers and commit messages in English. Commit messages: a short imperative subject, then why.

## Roadmap

Planned work lives in the [Amainar roadmap](https://github.com/users/freenandes/projects/2/views/1) on GitHub Projects: one milestone per version, starting with v0.1, the first public release.

## License

[MIT](LICENSE)
