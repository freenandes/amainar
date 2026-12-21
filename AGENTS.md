# AGENTS.md

Amainar is a minimalist macOS menu bar app: pause, see every open window with what you were doing there, go back.
A small, simple codebase is a feature.
`CLAUDE.md` only points here: keep agent instructions in this file.

## Language

- Reply in the language the user writes in. Code, comments, commit messages and instruction files in English.
- UI text, docs and comments in American English (color, recognize). English only for now.

## Product and privacy (no tool enforces these)

- Planned work lives in the [Amainar roadmap](https://github.com/users/freenandes/projects/2/views/1) as issues with a milestone, never in docs. Build only the current milestone.
- Nothing about the user leaves the Mac. The only network access is `UpdateCheck`, off until people turn it on; anything more is the maintainer's decision.
- No private APIs (e.g. `_AXUIElementGetWindow`): match AX windows to `SCWindow`s by pid, frame, title and on-screen state.
- No keyboard event tap: the shortcut is a Carbon hotkey (`GlobalShortcut`). Never depend on tools like Karabiner.
- Never log keystrokes, window titles or screen content. Log through `Log` at `.notice` (`.info` is dropped within minutes).
- Never persist thumbnails or recognized screen text.
- Default exclusions: only macOS apps that show secrets (Keychain Access, Passwords) and Amainar. Never add third-party apps.
- Exclusions stay editable and "Delete History…" stays reachable in Settings › Privacy.
- Don't recognize private browser windows by title: too fragile across browsers and languages.
- Sign with the team in the git-ignored `Local.xcconfig`, never ad hoc; keep the hardened runtime on and `get-task-allow` out.

## Code

- Plain SwiftUI views and a few `@Observable` models; AppKit only where SwiftUI can't (panel, menu bar, windows).
- Native macOS components first.
- No protocol without two real conformers today. No single-use helpers.
- Before adding code, look for existing code that does the same thing and reuse it. Make the smallest diff that solves the problem; deleting code is a valid solution.
- Put pure logic in `Core/` and unit-test it.
- Never block the main thread. Resize windows through `animator()`, never `setFrame(_:display:animate:)`.
- Destructive confirmations go through `Confirmation`: Cancel is the default button, by the user's choice.

## Docs and comments

- One home per fact. A comment says why the code is the way it is (a macOS quirk, a rejected option, a privacy reason), never what it does. This file holds rules an agent would get wrong that no check catches. README.md is for people: what Amainar does, building it, what it stores and what follows from these rules; it links here instead of repeating them. No new docs files.
- `scripts/check.sh` caps comment lines and the words in these docs. Stay well under the caps: before adding, cut what a check enforces, the code shows or another file already says. If nothing can go and the addition matters, ask the user to raise the cap: never leave it out quietly.

## Verifying

- After every change: `scripts/build.sh --test`, `scripts/build.sh`, then `scripts/check.sh`. Fix the code, not the budgets. Without Xcode (e.g. a Linux cloud agent), run only `scripts/check.sh` and say the build, tests and analyzer didn't run.
- Launch Amainar when development needs it, but ask the user first each time. Then quit only its pid (`pgrep -f 'build/Build/Products/Debug/Amainar.app'`) and `open` that app.
- Tests never disturb the desktop: windows through `TestWindows` or `Foreground`, no sound; render layouts to PNG.
- Tests share the app's UserDefaults domain: use test-only keys or a suite and clean up; never touch `KeyboardShortcuts_togglePause`.
- Drive UI tests with `NSApp.postEvent` key events; synthetic mouse clicks don't hit-test reliably.
- Read logs with `/usr/bin/log show --predicate 'subsystem == "dev.amainar.Amainar"'`; in zsh, `log` is a builtin.
- The signed build can wait on a keychain prompt: run it in the background and tell the user if it stalls.
- macOS may open any registered copy by bundle ID: find strays with `lsregister -dump`, remove them with `lsregister -u`.
- Inside `NSAlert.runModal` an awaiting test may not resume for minutes: queue events first, or test sheets instead.

## Git and CI

- Never commit to `main`: branch from an up-to-date `main` as `<type>/<short-name>` (feat, fix, docs, refactor, test, chore).
- Commit or push only when asked. Open the pull request with `gh pr create` (what, why, how tested); the user merges.
- Before a pull request that changes Swift, run `scripts/build.sh --analyze` in the background and fix what it reports.
- Don't edit `.swiftlint.yml`, `scripts/check.sh`, `.claude/settings.json`, hooks or CI config unless asked, never through the shell.
- Keep CI fast: no macOS job per pull request, no new workflows without asking.
