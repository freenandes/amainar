# Pausa — macOS app for resuming context

Working name. Reply in the language the user writes in. Code, identifiers and commits in English.

## Vision

A minimalist menu bar app for people who lose focus through constant context switching.
The user hits **pause** (global shortcut or menu bar icon) and a **bird's-eye view** of all open
windows appears, each with a summary of what they were doing there.

Principles:
- **Cover every app from day one**, even if the summary is rudimentary. Precision comes later.
- **Progressive summaries**: each window shows the basics immediately and gets richer as more information arrives.
- **Plain language**: "You were adjusting the pricing section", not technical metadata.
- **Separate half-done from barely-started**: windows with little focus time are visually de-emphasised,
  so they can be ignored guilt-free.
- **Everything stays local.** No data leaves the Mac. No network access unless explicitly decided otherwise.
- **Trust is the product**: default exclusions and clear control over what gets recorded.

## Layered architecture

### Continuous capture (background)
- `NSWorkspace.didActivateApplicationNotification` for app switches.
- `AXObserver` with `kAXFocusedWindowChangedNotification` and `kAXTitleChangedNotification`
  for window and title changes. Light polling (~2 s) as a safety net.
- Each event records: bundle id, pid, title, document (`kAXDocumentAttribute`), focus start and end.
- Stored in `~/Library/Application Support/Pausa/` (JSON in v0; SQLite/GRDB once it grows).

### Bird's-eye view (at pause time)
- Custom overlay: borderless full-screen `NSPanel`, on all Spaces, above normal windows.
  ESC closes it. Clicking a card activates the app and calls `AXRaise` on that window.
- Thumbnails via ScreenCaptureKit (`SCScreenshotManager` + `SCContentFilter(desktopIndependentWindow:)`),
  which captures covered windows. Minimised windows use the last cached thumbnail.
- Match AX windows to `SCWindow` by pid + title + frame. **Do not use private APIs**
  (e.g. `_AXUIElementGetWindow`).
- Cards sorted by most recent focus, not grouped by app.

### Layered summaries
1. **Instant (all apps):** app, title, document, focus time, "X min ago".
2. **Seconds later (all apps):** OCR of the thumbnail (Vision, `VNRecognizeTextRequest`) →
   on-device model (Foundation Models, macOS 26) → one sentence. Appears on the card when ready.
3. **Per-app adapters:** browsers (tabs and tab groups via AppleScript/extension), Claude Code sessions
   (transcripts in `~/.claude/projects/`), Mail, VS Code, etc. Common `WindowAdapter` interface.

Later: a session narrative at the top of the view ("You compared 3 suppliers and started the email")
with a suggested next step.

## Version plan
- **v0:** menu bar, global shortcut, focus logging, grid overlay with thumbnail, app, title,
  document, focus time and recency; click to return to a window; exclusions. *No AI.*
- **v1:** OCR + one locally generated sentence per window, loaded progressively.
- **v2:** adapters (browser, Claude Code) and more detail when a card is expanded.
- **v3:** session narrative and suggested next step.

## Privacy and exclusions
- Excluded by default: password managers (1Password, Bitwarden, Keychain Access, Passwords),
  private/incognito browser windows, the app itself.
- Editable exclusion list in settings (by bundle id).
- Never persist OCR text unless necessary; store only the summary.
- A "delete all history" option, always reachable.

## Stack and technical conventions
- Swift 6, SwiftUI + AppKit where needed (overlay, menu bar). Minimum target: macOS 14;
  Foundation Models features gated with `if #available(macOS 26, *)`.
- Project generated with **XcodeGen** (`project.yml`) so it can be built from the CLI with `xcodebuild`.
- `LSUIElement = YES` (no Dock icon).
- Global shortcut: `KeyboardShortcuts` package (sindresorhus). Default shortcut: ⌃⌥⌘P (three modifiers, rarely used by apps).
  Don't add a keyboard event tap for it: reading every keystroke conflicts with "trust is the product".
- Permissions: Screen Recording (`CGPreflightScreenCaptureAccess` / `CGRequestScreenCaptureAccess`) and
  Accessibility (`AXIsProcessTrustedWithOptions`). Short onboarding explaining why each is needed.
- Distributed outside the App Store (the Accessibility API is incompatible with the sandbox), notarised.
- **Always sign with the same identity (Apple Development)**: with ad-hoc signing macOS
  forgets the permissions on every build.
- Modules: `ActivityTracker`, `WindowCatalog`, `ThumbnailService`, `OverlayController`,
  `Summarizer` (v1), `Adapters/` (v2), `Settings`.

## How to work on this project
- One version at a time; don't write code for later versions ahead of time.
- After every change, build with `xcodebuild` and fix errors before reporting it done.
- When a step needs the user (granting permissions, testing the shortcut), stop and say exactly what to do.
- Write unit tests for pure logic (sorting, focus time, exclusions).
