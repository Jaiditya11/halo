# Halo

Your AI, always within reach. A floating macOS assistant summoned with ⌘⇧Space.

Halo answers through your own **Claude Code** install (`claude -p`), so usage
comes from your Claude plan — no API key. Install Claude Code and run `claude`
once to sign in.

## Build

```sh
./scripts/build-app.sh     # → build/Halo.app
open build/Halo.app
```

## Layout

| Path | Role |
|---|---|
| `App/` | Entry point, app delegate, menu-bar item |
| `Window/` | `FloatingPanel` (NSPanel) + `PanelController` (show/hide, frame persistence) |
| `Hotkey/` | Carbon global hotkey |
| `Assistant/` | `AssistantClient` protocol; `ClaudeCodeClient` runs the CLI and parses stream-json |
| `Conversation/` | `ConversationStore`: messages, session id, streaming state |
| `Settings/` | `SettingsStore` (model, CLI path) |
| `UI/` | SwiftUI views: chat, composer, Markdown, settings |

Claude Code runs isolated: only the `Read` tool, no MCP servers, no user
settings/hooks, Halo's own system prompt. Its working directory is
`~/Library/Application Support/Halo/Workspace`.
