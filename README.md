<p align="center">
  <img src="website/assets/icon.png" width="96" alt="Halo">
</p>

<h1 align="center">Halo</h1>

<p align="center">
  A tiny AI assistant that floats over your Mac. Highlight anything, press <b>⌘⇧Space</b>, and ask.<br>
  Runs on your existing Claude plan through Claude Code, so there's no API key.
</p>

<p align="center">
  <a href="https://ask-halo.com"><b>Download</b></a> · <a href="https://ask-halo.com">ask-halo.com</a>
</p>

<p align="center">
  <img src="docs/demo.gif" width="600" alt="Highlight text, press ⌘⇧Space, and Halo answers; then snap part of the screen and ask about it">
</p>

<p align="center">
  <a href="https://ask-halo.com/assets/halo-demo.mp4">▶︎ Watch the full demo video</a>
</p>

## What it does

- **⌘⇧Space from anywhere** brings up a floating chat over whatever you're doing. Esc hides it.
- **Selected text comes with you.** Highlight text in any app, press ⌘⇧Space, and it's already attached.
- **Snap your screen.** Drag over any area; the screenshot lands in the chat.
- **Drop or paste files and images** to ask about them.
- **Does things, with your OK.** Claude can create files or run commands; Halo asks first (Read only / Ask / Auto).
- **Streaming Markdown replies** with code highlighting, tables, and a collapsible thought process.
- Chat history, model switcher (Opus / Sonnet / Haiku), plan usage meter, light/dark/translucent themes, auto-updates.

## See it

<table>
  <tr>
    <td width="33%"><img src="docs/selected-text.jpg" alt="Highlighted email text summarised by Halo"></td>
    <td width="33%"><img src="docs/screenshot-capture.jpg" alt="Dragging over a chart with Halo's gold capture border"></td>
    <td width="33%"><img src="docs/screenshot-answer.jpg" alt="Halo explaining the chart from the screenshot"></td>
  </tr>
  <tr>
    <td align="center"><b>Just select it.</b><br>Highlight anything, press ⌘⇧Space.</td>
    <td align="center"><b>Snap your screen.</b><br>Drag over any area.</td>
    <td align="center"><b>Ask about it.</b><br>It lands in the chat.</td>
  </tr>
</table>

## Requirements

- macOS 14 or later
- [Claude Code](https://claude.com/claude-code) installed and signed in (run `claude` once in Terminal)
- A Claude Pro or Max plan

## How it works

Halo doesn't talk to any server of its own. Each message runs your local Claude Code CLI
(`claude -p --output-format stream-json`), so usage comes from your Claude plan and your chats go
from your Mac to Anthropic, the same as using Claude Code directly.

Claude Code runs isolated: Halo's own system prompt, a fixed tool list, none of your MCP servers,
hooks or settings, and a private working directory at `~/Library/Application Support/Halo/Workspace`.
Tool permission requests come back over Claude Code's stdio control protocol and show up as
Allow / Deny cards in Halo.

Selected text is read with the macOS Accessibility API (with a ⌘C fallback for apps that don't expose it),
and screenshots use the built-in `screencapture`. Both ask for permission the first time.

## Build from source

Needs Xcode 15+ (or the Swift 5.10 toolchain).

```sh
./scripts/build-app.sh       # → build/Halo.app (signed with your Apple Development cert if found, else ad-hoc)
./scripts/run.sh             # build, install to /Applications and launch
./scripts/run.sh stop        # quit Halo
```

Options:
- `HALO_DEV_IDENTITY=<cert name or SHA-1>` picks the signing certificate. A stable certificate keeps
  macOS privacy permissions (Accessibility, Screen Recording) across rebuilds; ad-hoc builds lose them.
- `HALO_SITE_URL=https://example.com` turns on auto-updates from `https://example.com/appcast.xml` (Sparkle).

Releases (`scripts/release.sh`, `scripts/make-dmg.sh`) build the DMG, the Sparkle update zip and appcast
for the website.

## Project layout

| Path | What's there |
|---|---|
| `Sources/Halo/App` | Entry point, app delegate, menu bar item |
| `Sources/Halo/Window` | The floating `NSPanel` and show/hide logic |
| `Sources/Halo/Hotkey` | Global ⌘⇧Space hotkey |
| `Sources/Halo/Assistant` | Claude Code client and stream-json parser, permissions, plan usage, selected text & screenshots |
| `Sources/Halo/Conversation` | Messages, streaming state, attachments, chat history |
| `Sources/Halo/Settings` | Preferences, launch at login |
| `Sources/Halo/UI` | SwiftUI views: chat, composer, Markdown, settings |
| `website/` | ask-halo.com (static site, deployed to Cloudflare Pages) |
| `functions/` | Cloudflare Pages Functions (download counter, waitlist) |
| `promo/` | Remotion project for the promo video |
| `scripts/` | Build, run, DMG and release scripts |

## Contributing

Issues and pull requests are welcome. For anything big, open an issue first so we can talk it through.

## License

[MIT](LICENSE) © 2026 Jaiditya Nair. Halo isn't affiliated with Anthropic; Claude and Claude Code are
Anthropic's products and are used under your own account.
