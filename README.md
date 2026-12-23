<p align="center"><img src=".github/readme/icon.png" width="96" height="96" align="absmiddle" alt="">&nbsp;&nbsp;Take a moment. Breathe.</p>

# Amainar

It's a small macOS menu bar app for picking up where you left off. Amainar is Portuguese sailing lingo for putting the sails down, meaning, to calm down and pay attention to your surroundings — the objective for us users.

Switching between apps all day makes it easy to lose the thread. This should help you take a break and focus on a pause and make it easy to return back to work. Open Amainar to show every open window at once. Each window should come with helpful details like how long you spent in each window, the last one you were in on each desktop, and more features to come [Amainar roadmap](https://github.com/users/freenandes/projects/2/views/1). Click on a window to go straight back to it and resume work.

![Opening Amainar from the menu bar, sorting the window cards and clicking one to go back to that window](.github/readme/preview.gif)

## Important notes

Amainar was built, mostly, with AI code gen. tools and reviewed by humans. As long as I'm the owner of this repo, the effort will be to minimize "slop" as much as possible and produce a clean architecture and design.

If you're an expert in Swift, and like the concept or even use the app out of need, I kindly ask for your [contribution](#contributing) to help point this project to the right direction. However minimal that contribution may be — thank you.

Your windows and history never leave your Mac. Amainar makes no network connections unless you turn on **Check for updates**: then it asks GitHub for the latest version number once a day. GitHub sees your IP address and nothing else about you.

## What it does (features)

- **Bird's-eye view.** Press the shortcut (default **⌃⌥⌘P**) or click the menu bar icon: every display shows a card for each of its windows, on every desktop (Space).
- **Each card shows** the window's thumbnail, app, title, open document and focus time since Amainar started.
- **Where you left off stands out.** The last window you were in on each desktop is at full strength; the rest are dimmed.
- **A note to yourself.** Point at a card, click **Add Note** and write where you left off, in up to 200 characters. It stays with its window, even when the app or Amainar restarts.
- **Back in one click.** Click a card to raise that exact window, even on another desktop or minimized. Esc, the shortcut or a click on empty space closes the view; locking your Mac doesn't.
- **Keep a window out.** From a card's **…** button or right-click: **Hide This Window** until it closes, or **Always Exclude** its app. The header's **2 hidden** menu shows a hidden window again.
- **Focus history** is recorded in the background and pauses while you're idle (5 minutes), asleep, locked or on the screensaver.
- **Private by default.** Keychain Access, Passwords and Amainar itself are never recorded or shown. Add your password manager, private browsers and any other app in Settings or from a card: **Amainar doesn't guess which apps are private.**
- **Incognito windows are left out** in Chrome, Edge, Brave and other Chromium browsers, which Amainar asks (Automation permission). Safari and Firefox don't say which windows are private: hide one from its card, or exclude the browser.

![Amainar's Settings: General, Privacy and About](.github/readme/settings.png)

## Installing

1. Download `Amainar-<version>.zip` from the [latest release](https://github.com/freenandes/amainar/releases/latest), open it and drag **Amainar** into **Applications**.
2. Open Amainar. The first time, macOS won't open it: close the message, without moving Amainar to the Trash.
3. In **System Settings › Privacy & Security**, scroll down to **Security**, click **Open Anyway** next to Amainar and confirm with your password or Touch ID.

macOS asks because Amainar isn't notarized, which takes a paid Apple Developer membership. It is signed by its developer, so your permissions carry over when you update: quit Amainar, replace it in Applications and, if macOS asks again, allow it the same way. With **Check for updates** on, a dot on the menu bar icon means there's a new version to download. Or [build it from source](#building).

## Using it

On first launch, Amainar asks for two permissions and explains why:

| Permission | Why | Without it |
|---|---|---|
| **Accessibility** | See which window has focus, read titles and raise the window you click. | Amainar can't work. |
| **Screen Recording** | Draw thumbnails, kept in memory only. Takes effect once Amainar reopens. | Cards show the app icon. |

- **Left-click** the menu bar icon to open the view; **right-click** it for the menu and **Settings**: open at login, update checks, thumbnails, the shortcut, the "Never recorded" list, history.
- **Changing the shortcut:** Apple's standard shortcuts and macOS's own are refused. One that a running app shows in its menus is saved with a warning, since Amainar's wins.
- **The screen-recording indicator** flashes when Amainar captures thumbnails, only as the view opens. Turn thumbnails off to avoid it.

## What's stored, and where

| What | Where | Notes |
|---|---|---|
| Focus history | `~/Library/Application Support/Amainar/focus-log.jsonl` | Per focus period: the app's bundle ID, a window ID that's new at each launch, start and end. Never titles, file names or paths. Kept a week by default; **Delete History…** in Settings › Privacy. |
| Notes | `~/Library/Application Support/Amainar/notes.json` | What you wrote, the app's bundle ID and, to find the window again, its frame, when it was last open and fingerprints (SHA-256) of its title and file. Deleted a month after the window is gone. |
| Settings | `defaults read dev.amainar.Amainar` | Shortcut, exclusions, thumbnails, history retention, card order, last Settings pane, last update check and its result. |
| Thumbnails | Memory only | Gone when Amainar quits. |

## Building

Requirements: macOS 14 or later, Xcode 16 or later (Swift 6), [XcodeGen](https://github.com/yonaskolb/XcodeGen), [SwiftLint](https://github.com/realm/SwiftLint), Xcode's Metal Toolchain (`xcodebuild -downloadComponent MetalToolchain`) and an **Apple Development** certificate.

```bash
brew install xcodegen swiftlint
echo 'DEVELOPMENT_TEAM = YOURTEAMID' > Local.xcconfig   # git ignores it
scripts/build.sh
open build/Build/Products/Debug/Amainar.app
```

Your team ID is in Xcode › Settings › Accounts, or the `OU` of your certificate. To see the welcome window again for one launch, keeping your setup, add `--args -hasCompletedOnboarding NO` to `open`.

```bash
scripts/build.sh --test    # unit tests, ad-hoc signed in build/adhoc/
scripts/build.sh --adhoc   # compile check only
scripts/build.sh --analyze # clean build that fails on warnings, then SwiftLint's analyzer (unused code)
scripts/build.sh --release # the zip to attach to a GitHub release
scripts/analyzed.sh        # did the analyzer pass on the code as it is now?
scripts/check.sh           # budgets, privacy greps, doc references and SwiftLint, in seconds
```

[scripts/check.sh](scripts/check.sh) keeps Amainar small with budgets that only go down; `git config core.hooksPath .githooks` runs it before every commit. CI runs it on every pull request, then [jscpd](https://github.com/kucherenko/jscpd) for duplicated code; the analyzer runs weekly.

The Xcode project is generated from `project.yml` on every build and isn't in git. To work in Xcode, run `xcodegen generate` and open `Amainar.xcodeproj`.

## What's in the repo

```
Amainar/
  App/               lifecycle, menu bar icon, shortcut, logging
  ActivityTracker/   focus recording and the focus log
  WindowCatalog/     open windows, via Accessibility
  Thumbnails/        ScreenCaptureKit thumbnails
  OverlayController/ the bird's-eye view
  Components/        rows shared by Settings and onboarding
  Settings/          settings window and exclusions
  Onboarding/        the welcome window
  Core/              pure logic, unit-tested
AmainarTests/        unit tests, run inside the app
scripts/             build, test and check
```

Only Apple's frameworks, including Carbon for the global shortcut.

## Worth knowing before you change things

- **Sign with the same identity every time.** macOS ties the Accessibility and Screen Recording permissions to the signature: an ad-hoc build or another team is a new app, and your permissions stop applying. `--test` and `--adhoc` build a separate copy and unregister it afterwards.
- **No debugger on the signed build.** Its hardened runtime keeps other processes from injecting code and borrowing Amainar's permissions, debuggers included.
- **No App Sandbox, so no Mac App Store.** The Accessibility API doesn't work in the sandbox.
- **Thumbnails are matched to windows by process, position, size and title.** The exact link would need a private API.
- **Accessibility only sees the current desktop.** Amainar remembers windows as you visit desktops and lists the rest through ScreenCaptureKit.
- **The shortcut is a standard macOS hotkey, so Amainar never sees your typing.** Keys macOS or another app already uses never reach it, and secure keyboard input (password fields, a stuck login window) blocks every app's hotkeys; Amainar's menu warns about that.
- **Diagnostics** never include what you type or window titles: `/usr/bin/log show --last 10m --predicate 'subsystem == "dev.amainar.Amainar"'`.

## Contributing

[AGENTS.md](AGENTS.md) holds the conventions, for people and coding AI agents alike. Work on the current [roadmap](#roadmap) milestone, on a branch: `main` takes only pull requests. Before opening one, try the change in the app, and these must pass:

```bash
scripts/check.sh
scripts/build.sh --test
scripts/build.sh --analyze
scripts/build.sh
```

## Roadmap

[Amainar roadmap](https://github.com/users/freenandes/projects/2/views/1) on GitHub Projects.

## License

[MIT](LICENSE)
