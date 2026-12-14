import Foundation
import Testing
@testable import Clause

@Suite("SetupSnippets")
struct SetupGuideTests {
    @Test("mcpExecutablePath resolves Contents/MacOS/clause-mcp under the given bundle")
    func executablePathFromBundle() {
        let customBundle = URL(fileURLWithPath: "/Users/dev/Derived Data/Clause.app")
        let path = SetupSnippets.mcpExecutablePath(bundleURL: customBundle)
        #expect(path == "/Users/dev/Derived Data/Clause.app/Contents/MacOS/clause-mcp")
    }

    @Test("claudeCodeJSON produces valid JSON with the given command path")
    func claudeCodeJSONValid() throws {
        let customPath = "/Users/dev/Builds/Clause.app/Contents/MacOS/clause-mcp"
        let json = SetupSnippets.claudeCodeJSON(commandPath: customPath)
        #expect(!json.contains("/Applications"))

        let parsed = try JSONSerialization.jsonObject(with: Data(json.utf8))
        let root = try #require(parsed as? [String: Any])
        let servers = try #require(root["mcpServers"] as? [String: Any])
        let clause = try #require(servers["clause"] as? [String: Any])
        #expect(clause["command"] as? String == customPath)
    }

    @Test("claudeCodeJSON escapes quotes and backslashes in command path")
    func claudeCodeJSONEscaping() throws {
        let trickyPath = #"/tmp/dir "quoted"\sub/Clause.app/Contents/MacOS/clause-mcp"#
        let json = SetupSnippets.claudeCodeJSON(commandPath: trickyPath)
        let parsed = try JSONSerialization.jsonObject(with: Data(json.utf8))
        let root = try #require(parsed as? [String: Any])
        let servers = try #require(root["mcpServers"] as? [String: Any])
        let clause = try #require(servers["clause"] as? [String: Any])
        #expect(clause["command"] as? String == trickyPath)
    }

    @Test("codexTOML includes command path and herdr env_vars")
    func codexTOMLIncludesEnvVars() {
        let customPath = "/Users/dev/Builds/Clause.app/Contents/MacOS/clause-mcp"
        let toml = SetupSnippets.codexTOML(commandPath: customPath)
        #expect(toml.contains("[mcp_servers.clause]"))
        #expect(toml.contains(#"command = "/Users/dev/Builds/Clause.app/Contents/MacOS/clause-mcp""#))
        #expect(toml.contains(#"env_vars = ["HERDR_WORKSPACE_ID", "HERDR_PANE_ID", "HERDR_SOCKET_PATH"]"#))
    }

    @Test("agentRules matches the README Clause Decision Board rule block")
    func agentRulesVerbatim() {
        let expected = """
        ## Clause Decision Board

        - When the `clause` MCP tools are available, post a one-line headline with `add_note` (type `decision`) whenever you hand a decision topic to another agent or ask the user to decide something. Do not prefix it with the project name.
        - When the answer comes back, `edit_note` that note by its ref (for example `D-12`) with status `decided`. When the user asks about a ref, look it up with `list_notes`.
        - Decisions only. Do not mirror routine status updates to the board.
        """
        #expect(SetupSnippets.agentRules == expected)
    }

    @Test("connectionStatusText formats zero, singular, and plural counts")
    func connectionStatusFormatting() {
        #expect(SetupSnippets.connectionStatusText(connectedClients: -1) == "No agent connected yet")
        #expect(SetupSnippets.connectionStatusText(connectedClients: 0) == "No agent connected yet")
        #expect(SetupSnippets.connectionStatusText(connectedClients: 1) == "1 agent connected")
        #expect(SetupSnippets.connectionStatusText(connectedClients: 2) == "2 agents connected")
    }
}
