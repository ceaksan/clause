import Foundation
import SwiftUI

enum SetupSnippets {
    static func mcpExecutablePath(bundleURL: URL = Bundle.main.bundleURL) -> String {
        bundleURL.appendingPathComponent("Contents/MacOS/clause-mcp").path
    }

    private static func quotedString(_ value: String) -> String {
        var escaped = "\""
        for scalar in value.unicodeScalars {
            switch scalar {
            case "\"":
                escaped += "\\\""
            case "\\":
                escaped += "\\\\"
            case "\n":
                escaped += "\\n"
            case "\r":
                escaped += "\\r"
            case "\t":
                escaped += "\\t"
            case "\u{08}":
                escaped += "\\b"
            case "\u{0C}":
                escaped += "\\f"
            case let c where c.value < 0x20:
                escaped += String(format: "\\u%04X", c.value)
            default:
                escaped.unicodeScalars.append(scalar)
            }
        }
        escaped += "\""
        return escaped
    }

    static func claudeCodeJSON(commandPath: String = mcpExecutablePath()) -> String {
        """
        {
          "mcpServers": {
            "clause": {
              "command": \(quotedString(commandPath))
            }
          }
        }
        """
    }

    static func codexTOML(commandPath: String = mcpExecutablePath()) -> String {
        """
        [mcp_servers.clause]
        command = \(quotedString(commandPath))
        env_vars = ["HERDR_WORKSPACE_ID", "HERDR_PANE_ID", "HERDR_SOCKET_PATH"]
        """
    }

    static let agentRules: String = """
    ## Clause Decision Board

    - When the `clause` MCP tools are available, post a one-line headline with `add_note` (type `decision`) whenever you hand a decision topic to another agent or ask the user to decide something. Do not prefix it with the project name.
    - When the answer comes back, `edit_note` that note by its ref (for example `D-12`) with status `decided`. When the user asks about a ref, look it up with `list_notes`.
    - Decisions only. Do not mirror routine status updates to the board.
    """

    static func connectionStatusText(connectedClients: Int) -> String {
        switch connectedClients {
        case ...0:
            return "No agent connected yet"
        case 1:
            return "1 agent connected"
        default:
            return "\(connectedClients) agents connected"
        }
    }
}

struct SetupGuideView: View {
    @Environment(SocketServer.self) private var socketServer: SocketServer?
    var commandPath: String = SetupSnippets.mcpExecutablePath()
    var showEmptyHeading: Bool = false
    var onDone: (() -> Void)? = nil

    private var connectedClients: Int {
        socketServer?.connectedClientCount ?? 0
    }

    var body: some View {
        VStack(spacing: 0) {
            if let onDone {
                HStack(spacing: 8) {
                    Text("Setup")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color(white: 0.75))

                    Spacer()

                    Button("Done") { onDone() }
                        .keyboardShortcut(.cancelAction)
                        .font(.system(size: 11))
                        .controlSize(.small)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color(white: 0.05))

                Divider().background(Color(white: 0.17))
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if showEmptyHeading {
                        Text("No notes yet")
                            .font(.system(size: 13))
                            .foregroundStyle(Color(white: 0.33))
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.vertical, 6)
                    }

                    HStack(spacing: 6) {
                        Circle()
                            .fill(connectedClients > 0 ? NoteRowView.decidedColor : Color(white: 0.33))
                            .frame(width: 6, height: 6)
                        Text(SetupSnippets.connectionStatusText(connectedClients: connectedClients))
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(connectedClients > 0 ? Color(white: 0.7) : Color(white: 0.4))
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 8)
                    .padding(.horizontal, 10)
                    .background(RoundedRectangle(cornerRadius: 6).fill(Color(white: 0.1)))
                    .accessibilityElement(children: .combine)

                    SnippetBlock(
                        title: "Claude Code",
                        subtitle: "~/.claude.json",
                        code: SetupSnippets.claudeCodeJSON(commandPath: commandPath)
                    )

                    SnippetBlock(
                        title: "Codex",
                        subtitle: "~/.codex/config.toml",
                        code: SetupSnippets.codexTOML(commandPath: commandPath)
                    )

                    SnippetBlock(
                        title: "Agent rules",
                        subtitle: "CLAUDE.md / AGENTS.md",
                        code: SetupSnippets.agentRules
                    )
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 12)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(white: 0.075))
    }
}

private struct SnippetBlock: View {
    let title: String
    let subtitle: String
    let code: String

    @State private var copied = false
    @State private var resetTask: Task<Void, Never>?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color(white: 0.75))
                    .lineLimit(1)

                Text(subtitle)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(Color(white: 0.4))
                    .lineLimit(1)
                    .truncationMode(.middle)

                Spacer(minLength: 4)

                Button(action: copyCode) {
                    HStack(spacing: 3) {
                        Image(systemName: copied ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 9))
                        Text(copied ? "Copied" : "Copy")
                            .font(.system(size: 10, design: .monospaced))
                    }
                    .foregroundStyle(Color(white: copied ? 0.8 : 0.55))
                }
                .buttonStyle(.plain)
                .focusable(false)
                .help("Copy \(title)")
                .accessibilityLabel(copied ? "Copied \(title)" : "Copy \(title)")
            }

            Text(code)
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(Color(white: 0.72))
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
                .padding(.vertical, 8)
                .padding(.horizontal, 10)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color(white: 0.08)))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color(white: 0.2), lineWidth: 1))
        }
        .onDisappear {
            resetTask?.cancel()
        }
    }

    private func copyCode() {
        NoteRowView.copyToPasteboard(code)
        copied = true
        resetTask?.cancel()
        resetTask = Task {
            try? await Task.sleep(for: .seconds(1.2))
            guard !Task.isCancelled else { return }
            copied = false
        }
    }
}
