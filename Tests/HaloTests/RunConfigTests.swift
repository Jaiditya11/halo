import XCTest
@testable import Halo

final class RunConfigTests: XCTestCase {
    private let base = "You are Halo, a fast AI assistant that floats on the user's Mac desktop. " +
        "Answer directly and concisely in Markdown; go into depth only when asked. " +
        "When the user attaches files, they are referenced by path in the message: read them with the Read tool before answering. " +
        "When the user's message contains a URL, fetch it with WebFetch and use its content; if it can't be fetched, say so briefly. " +
        "Your working directory is Halo's private workspace, not the user's project: use absolute paths " +
        "(e.g. ~/Desktop is \(NSHomeDirectory())/Desktop) when the user names a location."

    private var readOnlyPrompt: String {
        base + " You cannot create or change files or run commands in this mode; if asked, " +
            "say that the user can allow it under Settings → Permissions, then give the content inline instead."
    }

    private var actingPrompt: String {
        base + " When the user asks you to create or change files or run something on their Mac, " +
            "do it directly with your tools; the user approves actions in Halo. Keep the chat reply short and say what you did."
    }

    private func arguments(_ config: RunConfig, session: String? = nil) -> [String] {
        ClaudeCodeClient.arguments(for: AssistantRequest(
            prompt: "hi", sessionID: session, model: "haiku",
            workingDirectory: URL(fileURLWithPath: "/tmp"), claudePath: nil, config: config))
    }

    private func chatArguments(tools: String, prompt: String) -> [String] {
        ["-p",
         "--output-format", "stream-json",
         "--verbose",
         "--include-partial-messages",
         "--input-format", "stream-json",
         "--permission-prompt-tool", "stdio",
         "--model", "haiku",
         "--tools", tools,
         "--allowedTools", "WebFetch,WebSearch",
         "--strict-mcp-config",
         "--setting-sources", "project",
         "--disable-slash-commands",
         "--system-prompt", prompt,
         "--settings", #"{"showThinkingSummaries": true}"#]
    }

    private let full = "Read,Write,Edit,Bash,Glob,Grep,WebFetch,WebSearch"

    func testReadOnlyChat() {
        XCTAssertEqual(arguments(.chat(.readOnly)), chatArguments(tools: "Read,WebFetch", prompt: readOnlyPrompt))
    }

    func testAskChat() {
        XCTAssertEqual(arguments(.chat(.ask)), chatArguments(tools: full, prompt: actingPrompt))
    }

    func testAutoChatWithSession() {
        XCTAssertEqual(arguments(.chat(.auto), session: "abc"),
                       chatArguments(tools: full, prompt: actingPrompt) + ["--permission-mode", "auto", "--resume", "abc"])
    }

    func testWorkflowAgent() {
        let config = RunConfig(tools: ["Read", "Write"], allowedTools: [], mcpConfig: URL(fileURLWithPath: "/tmp/m.json"),
                               agent: "form-filler", systemPrompt: nil, slashCommandsEnabled: false,
                               permissionMode: .ask, apiKey: nil, forwardsToolEvents: true)
        let args = arguments(config)
        XCTAssertFalse(args.contains("--system-prompt"))
        XCTAssertFalse(args.contains("--allowedTools"))
        XCTAssertTrue(args.contains("--strict-mcp-config"))
        XCTAssertEqual(args.firstIndex(of: "--agent").map { args[$0 + 1] }, "form-filler")
        XCTAssertEqual(args.firstIndex(of: "--mcp-config").map { args[$0 + 1] }, "/tmp/m.json")
        XCTAssertEqual(args.firstIndex(of: "--setting-sources").map { args[$0 + 1] }, "project")
    }

    func testAPIKeyOnlyWhenConfigured() {
        XCTAssertNil(ClaudeCodeClient.environment(cliDirectory: "/bin")["ANTHROPIC_API_KEY"])
        XCTAssertEqual(ClaudeCodeClient.environment(cliDirectory: "/bin", apiKey: "k")["ANTHROPIC_API_KEY"], "k")
    }

    func testTokensRunPerMessage() {
        var parser = StreamParser()
        _ = parser.consume(#"{"type":"stream_event","event":{"type":"message_start","message":{"id":"m1","usage":{"input_tokens":10,"cache_creation_input_tokens":5,"cache_read_input_tokens":100,"output_tokens":1}}}}"#)
        let events = parser.consume(#"{"type":"stream_event","event":{"type":"message_delta","usage":{"output_tokens":42}}}"#)
        guard case .tokens(let id, let count)? = events.first else { return XCTFail("no token event") }
        XCTAssertEqual(id, "m1")
        XCTAssertEqual(count, TokenCount(input: 15, output: 42, cached: 100))
    }
}
