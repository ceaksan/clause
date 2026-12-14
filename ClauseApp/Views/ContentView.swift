import SwiftUI
import ClauseShared

struct ContentView: View {
    @Environment(NoteStore.self) private var noteStore
    @Environment(SocketServer.self) private var socketServer: SocketServer?
    @State private var inputText = ""
    @State private var selectedType: Note.NoteType = .note
    @State private var isFloating = true
    @State private var showingSetup = false
    @State private var pendingClear: NoteStore.WorkspaceGroup?
    @State private var pendingDelete: Note?
    @State private var pendingDeleteCompleted: PendingCompletedDeletion?

    private struct PendingCompletedDeletion {
        let scope: NoteStore.CompletedScope
        let targetLabel: String?
        let count: Int

        var dialogTitle: String {
            if let targetLabel {
                return "Delete completed in \(targetLabel)?"
            }
            return "Delete all completed?"
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            titleBar

            if let problem = noteStore.saveError ?? socketServer?.startError {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(NoteRowView.warningColor)
                    Text(problem)
                        .font(.system(size: 11))
                        .foregroundStyle(Color(white: 0.9))
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(NoteRowView.warningColor.opacity(0.18))
                .accessibilityElement(children: .combine)
            }

            Divider().background(Color(white: 0.17))

            if noteStore.notes.isEmpty {
                emptyView
            } else {
                board
            }

            Divider().background(Color(white: 0.17))

            InputBar(text: $inputText, selectedType: $selectedType) {
                submitNote()
            }
        }
        .background(Color(white: 0.075))
        .frame(minWidth: 280, minHeight: 300)
        .sheet(isPresented: $showingSetup) {
            SetupGuideView(onDone: { showingSetup = false })
                .environment(socketServer)
                .frame(minWidth: 280, idealWidth: 320, minHeight: 300, idealHeight: 420)
        }
        .confirmationDialog(
            "Clear \(pendingClear?.label ?? pendingClear?.id ?? "workspace")?",
            isPresented: Binding(get: { pendingClear != nil }, set: { if !$0 { pendingClear = nil } }),
            presenting: pendingClear
        ) { workspace in
            Button("Clear \(workspace.panes.reduce(0) { $0 + $1.notes.count }) notes", role: .destructive) {
                _ = noteStore.clearWorkspace(workspace.id)
            }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("Notes and private memos in this workspace are deleted. This cannot be undone.")
        }
        .confirmationDialog(
            "Delete \(pendingDelete?.ref ?? "note")?",
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
            presenting: pendingDelete
        ) { note in
            Button("Delete", role: .destructive) {
                _ = noteStore.deleteNote(id: note.id)
            }
            Button("Cancel", role: .cancel) {}
        } message: { note in
            Text("\"\(note.text.prefix(80))\" and its private memo are deleted. This cannot be undone.")
        }
        .confirmationDialog(
            pendingDeleteCompleted?.dialogTitle ?? "Delete completed?",
            isPresented: Binding(get: { pendingDeleteCompleted != nil }, set: { if !$0 { pendingDeleteCompleted = nil } }),
            presenting: pendingDeleteCompleted
        ) { pending in
            Button("Delete \(pending.count) completed", role: .destructive) {
                _ = noteStore.deleteCompleted(pending.scope)
            }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("Decided decisions and done todos are deleted with their private memos. This cannot be undone.")
        }
    }

    private var titleBar: some View {
        HStack(spacing: 8) {
            Text("Clause")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color(white: 0.75))

            Spacer()

            if noteStore.openDecisionCount > 0 {
                openPill(noteStore.openDecisionCount)
            }

            if noteStore.completedCount > 0 {
                deleteCompletedButton(help: "Delete all completed") {
                    pendingDeleteCompleted = PendingCompletedDeletion(
                        scope: .all,
                        targetLabel: nil,
                        count: noteStore.completedCount
                    )
                }
            }

            Button(action: { showingSetup = true }) {
                Image(systemName: "questionmark.circle")
                    .font(.system(size: 10))
                    .foregroundStyle(showingSetup ? Color(white: 0.83) : Color(white: 0.33))
            }
            .buttonStyle(.plain)
            .focusable(false)
            .help("Setup")
            .accessibilityLabel("Setup")

            Button(action: { toggleFloating() }) {
                Image(systemName: isFloating ? "pin.fill" : "pin.slash")
                    .font(.system(size: 10))
                    .foregroundStyle(isFloating ? Color(white: 0.83) : Color(white: 0.33))
            }
            .buttonStyle(.plain)
            .focusable(false)
            .help(isFloating ? "Unpin from top" : "Pin to top")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color(white: 0.05))
    }

    private var board: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                if !noteStore.userNotes.isEmpty {
                    let userCompleted = Self.completedCount(noteStore.userNotes)
                    VStack(alignment: .leading, spacing: 6) {
                        workspaceHeader(
                            title: "You",
                            subtitle: nil,
                            open: 0,
                            onDeleteCompleted: userCompleted > 0 ? {
                                pendingDeleteCompleted = PendingCompletedDeletion(
                                    scope: .user,
                                    targetLabel: "You",
                                    count: userCompleted
                                )
                            } : nil,
                            onClear: nil
                        )
                        ForEach(noteStore.userNotes) { row($0) }
                    }
                }

                ForEach(noteStore.workspaceGroups) { workspace in
                    let workspaceNotes = workspace.panes.flatMap(\.notes)
                    let workspaceCompleted = Self.completedCount(workspaceNotes)
                    VStack(alignment: .leading, spacing: 10) {
                        workspaceHeader(
                            title: workspace.label ?? workspace.id,
                            subtitle: Self.workspaceSubtitle(workspace),
                            open: noteStore.workspaceGroups.count > 1 ? Self.openCount(workspaceNotes) : 0,
                            onDeleteCompleted: workspaceCompleted > 0 ? {
                                pendingDeleteCompleted = PendingCompletedDeletion(
                                    scope: .workspace(workspace.id),
                                    targetLabel: workspace.label ?? workspace.id,
                                    count: workspaceCompleted
                                )
                            } : nil,
                            onClear: { pendingClear = workspace }
                        )
                        ForEach(workspace.panes) { pane in
                            paneGroup(pane, workspaceId: workspace.id)
                        }
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 12)
        }
    }

    private func workspaceHeader(
        title: String,
        subtitle: String?,
        open: Int,
        onDeleteCompleted: (() -> Void)?,
        onClear: (() -> Void)?
    ) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(title)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Color(white: 0.95))
                .lineLimit(1)
                .truncationMode(.middle)
            if let subtitle {
                Text(subtitle)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(Color(white: 0.4))
                    .lineLimit(1)
                    .truncationMode(.head)
                    .help(subtitle)
            }
            Spacer()
            if open > 0 { openPill(open) }
            if let onDeleteCompleted {
                deleteCompletedButton(action: onDeleteCompleted)
            }
            if let onClear {
                Button(action: onClear) {
                    Image(systemName: "trash")
                        .font(.system(size: 10))
                        .foregroundStyle(Color(white: 0.38))
                }
                .buttonStyle(.plain)
                .focusable(false)
                .help("Clear this workspace")
            }
        }
        .padding(.horizontal, 4)
    }

    private func paneGroup(_ pane: NoteStore.PaneGroup, workspaceId: String) -> some View {
        let paneCompleted = Self.completedCount(pane.notes)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Image(systemName: "terminal")
                    .font(.system(size: 9))
                Text(pane.label ?? pane.id)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color(white: 0.7))
                if pane.label != nil {
                    Text(pane.id)
                        .font(.system(size: 10, design: .monospaced))
                }
                Spacer()
                if paneCompleted > 0 {
                    deleteCompletedButton {
                        pendingDeleteCompleted = PendingCompletedDeletion(
                            scope: .pane(workspaceId: workspaceId, paneId: pane.id),
                            targetLabel: pane.label ?? (pane.id.isEmpty ? "pane" : pane.id),
                            count: paneCompleted
                        )
                    }
                }
            }
            .foregroundStyle(Color(white: 0.4))
            .padding(.leading, 2)
            .padding(.bottom, 2)

            ForEach(pane.notes) { row($0) }
        }
        .padding(.leading, 10)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(Color(white: 0.2))
                .frame(width: 1)
                .padding(.vertical, 2)
        }
        .padding(.leading, 4)
    }

    private func deleteCompletedButton(help: String = "Delete completed", action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "checkmark.circle.badge.xmark")
                .font(.system(size: 10))
                .foregroundStyle(Color(white: 0.38))
        }
        .buttonStyle(.plain)
        .focusable(false)
        .help(help)
        .accessibilityLabel(help)
    }

    private func openPill(_ count: Int) -> some View {
        Text("\(count) open")
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(NoteRowView.sentColor)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(NoteRowView.sentColor.opacity(0.14)))
    }

    private var emptyView: some View {
        SetupGuideView(showEmptyHeading: true)
    }

    private func row(_ note: Note) -> some View {
        NoteRowView(
            note: note,
            onToggleCompleted: { _ = noteStore.editNote(id: note.id, completed: !note.completed) },
            onSaveMemo: { noteStore.setMemo(id: note.id, $0) },
            onSetStatus: { _ = noteStore.editNote(id: note.id, status: $0) },
            onDelete: { pendingDelete = note }
        )
        .contextMenu {
            if let ref = note.ref {
                Button("Copy ID \(ref)") { NoteRowView.copyToPasteboard(ref) }
            }
            if let action = NoteRowView.statusAction(for: note) {
                Button(action.label) {
                    _ = noteStore.editNote(id: note.id, status: action.status)
                }
                if note.memo != nil {
                    Button("Delete private note") { noteStore.setMemo(id: note.id, "") }
                }
            }
            Divider()
            Button("Delete…", role: .destructive) {
                pendingDelete = note
            }
        }
    }

    static func workspaceSubtitle(_ workspace: NoteStore.WorkspaceGroup) -> String? {
        if workspace.id.hasPrefix("local:/") {
            return (String(workspace.id.dropFirst("local:".count)) as NSString).abbreviatingWithTildeInPath
        }
        guard let label = workspace.label, !workspace.id.hasPrefix("local") else { return nil }
        return workspace.id == label ? nil : workspace.id
    }

    static func openCount(_ notes: [Note]) -> Int {
        notes.filter { $0.type == .decision && $0.status == .sent }.count
    }

    static func completedCount(_ notes: [Note]) -> Int {
        notes.filter(\.isFinished).count
    }

    private func submitNote() {
        let trimmed = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        noteStore.addNote(text: trimmed, source: .user, type: selectedType)
        inputText = ""
    }

    private func toggleFloating() {
        isFloating.toggle()
        if let window = NSApp.windows.first {
            window.level = isFloating ? .floating : .normal
        }
    }
}
