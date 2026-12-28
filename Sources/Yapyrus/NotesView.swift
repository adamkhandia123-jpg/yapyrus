import AppKit
import SwiftUI

struct NotesView: View {
    let notes: Notes
    let record: () -> Void
    @State private var copied = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Notes").font(.system(size: 28, weight: .light))
                Spacer()
                if !notes.all.isEmpty {
                    Button(copied ? "Copied" : "Copy all") {
                        Paster.copy(notes.markdown)
                        copied = true
                    }
                    .buttonStyle(PillButton())
                }
                Button(action: record) {
                    HStack(spacing: 6) {
                        Circle().fill(Theme.red).frame(width: 8, height: 8)
                        Text("New note")
                    }
                }
                .buttonStyle(PillButton())
            }
            .padding(.horizontal, 18).padding(.top, 34).padding(.bottom, 12)

            if notes.all.isEmpty { empty } else { list }
            if notes.lastDeleted != nil {
                HStack {
                    Text("Note deleted").font(.system(size: 12))
                    Spacer()
                    Button("Undo") { notes.undoDelete() }.buttonStyle(PillButton())
                }
                .padding(.horizontal, 18).padding(.vertical, 10)
                .background { Theme.red }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.75), value: notes.all.map(\.id))
        .animation(.smooth(duration: 0.25), value: notes.lastDeleted)
        .ignoresSafeArea(edges: .top)
        .foregroundStyle(.white)
        .frame(minWidth: 300, minHeight: 260)
        .background { Theme.ink }
        .onChange(of: notes.all) { copied = false }
        .environment(\.colorScheme, .dark)
    }

    private var list: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                ForEach(notes.all) { NoteCard(note: $0, notes: notes).transition(.scale(scale: 0.9).combined(with: .opacity)) }
            }
            .padding(.horizontal, 14).padding(.bottom, 14)
        }
        .scrollIndicators(.never)
    }

    private var empty: some View {
        VStack(spacing: 8) {
            Text("No notes yet").font(.system(size: 15, weight: .medium))
            Text("Double-tap \(TalkKey.chosen.name) in any app, say your note, then press Enter.")
                .font(.system(size: 13)).foregroundStyle(Theme.quiet).multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// The notes tab: write or say one at the top, and the rest fill the page like cards on a board.
struct NotesPage: View {
    let notes: Notes
    let record: () -> Void
    let float: () -> Void
    @Environment(\.room) private var room
    @State private var draft = ""
    @State private var search = ""
    @State private var copied = false
    @FocusState private var writing: Bool

    private var shown: [Note] {
        let wanted = search.trimmingCharacters(in: .whitespaces)
        return wanted.isEmpty ? notes.all : notes.all.filter { $0.text.localizedCaseInsensitiveContains(wanted) }
    }

    /// Dealt out in turn, so the newest are always along the top.
    static func deal(_ notes: [Note], into count: Int) -> [[Note]] {
        (0..<max(1, count)).map { column in notes.indices.filter { $0 % max(1, count) == column }.map { notes[$0] } }
    }

    var body: some View {
        VStack(spacing: 12) {
            PageTitle(title: "Notes", detail: "Double-tap \(TalkKey.chosen.name) in any app to say one, or write it here. They’re saved on this Mac until you delete them.")
            composer.entrance(1)
            if notes.lastDeleted != nil {
                HStack {
                    Text("Note deleted").font(.system(size: 13, weight: .medium))
                    Spacer()
                    Button("Undo") { notes.undoDelete() }.buttonStyle(PillButton())
                }
                .padding(.horizontal, 18).padding(.vertical, 10)
                .background(Theme.red, in: .capsule)
                .transition(.scale(scale: 0.95).combined(with: .opacity))
            }
            if notes.all.isEmpty { nothing("No notes yet", "Your first one will land here.") }
            else if shown.isEmpty { nothing("Nothing matches", "Try a different word.") }
            else {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(Array(Self.deal(shown, into: max(2, Int(room.size.width / 380))).enumerated()), id: \.offset) { _, column in
                        LazyVStack(spacing: 12) {
                            ForEach(column) { NoteCard(note: $0, notes: notes, roomy: true).transition(.scale(scale: 0.9).combined(with: .opacity)) }
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.78), value: notes.all.map(\.id))
        .animation(.smooth(duration: 0.25), value: notes.lastDeleted)
        .animation(.smooth(duration: 0.2), value: search)
        .onChange(of: notes.all) { copied = false }
    }

    private var composer: some View {
        Tile(title: "New note") {
            TextField("New note", text: $draft, prompt: Text("Write something down").foregroundStyle(.white.opacity(0.5)), axis: .vertical)
                .labelsHidden().textFieldStyle(.plain).font(.system(size: 18, weight: .light)).lineLimit(1...8)
                .focused($writing).onSubmit(add)
            HStack(spacing: 8) {
                Button("Save", action: add).buttonStyle(PillButton(prominent: true)).disabled(!draft.contains { !$0.isWhitespace })
                Button(action: record) {
                    HStack(spacing: 6) {
                        Circle().fill(Theme.red).frame(width: 8, height: 8)
                        Text("Say it")
                    }
                }
                Spacer()
                if !notes.all.isEmpty {
                    TextField("Search notes", text: $search, prompt: Text("Search").foregroundStyle(.white.opacity(0.5)))
                        .labelsHidden().textFieldStyle(.plain).font(.system(size: 13))
                        .padding(.horizontal, 13).padding(.vertical, 6).frame(width: 170)
                        .background(.white.opacity(0.08), in: .capsule)
                    Button(copied ? "Copied" : "Copy all") {
                        Paster.copy(notes.markdown)
                        copied = true
                    }
                }
                Button("Float", action: float).help("Keeps your notes in a small window on top of other apps")
            }
            .buttonStyle(PillButton())
        }
    }

    private func nothing(_ title: String, _ detail: String) -> some View {
        VStack(spacing: 8) {
            Text(title).font(.system(size: 22, weight: .light))
            Caption(detail)
        }
        .frame(maxWidth: .infinity, minHeight: max(220, room.size.height - 460))
        .background(Theme.tile.opacity(0.5), in: .rect(cornerRadius: 26, style: .continuous))
    }

    private func add() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        notes.add(text)
        draft = ""
        search = ""
        writing = true
    }
}

private struct NoteCard: View {
    let note: Note
    let notes: Notes
    var roomy = false
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Empty note", text: Binding(get: { note.text }, set: { notes.edit(note.id, $0) }), axis: .vertical)
                .textFieldStyle(.plain).font(.system(size: roomy ? 16 : 14)).lineSpacing(roomy ? 3 : 0)
            HStack(spacing: 6) {
                Text(when).font(.system(size: 11, design: .monospaced)).foregroundStyle(Theme.quiet)
                Spacer()
                Button(copied ? "Copied" : "Copy") {
                    Paster.copy(note.text)
                    copied = true
                }
                Button("Delete") { notes.delete(note) }
            }
            .buttonStyle(PillButton())
        }
        .padding(roomy ? 18 : 14)
        .background(Theme.tile, in: .rect(cornerRadius: roomy ? 26 : 20, style: .continuous))
    }

    private var when: String {
        Calendar.current.isDateInToday(note.date)
            ? "Today \(note.date.formatted(date: .omitted, time: .shortened))"
            : note.date.formatted(.dateTime.day().month().hour().minute())
    }
}

/// Floats above other windows and full-screen apps without taking you out of them.
@MainActor
final class NotesWindow {
    private let notes: Notes
    private let record: () -> Void
    private var panel: NSPanel?

    init(notes: Notes, record: @escaping () -> Void) {
        self.notes = notes
        self.record = record
    }

    func show() {
        if panel == nil {
            let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 360, height: 480),
                            styleMask: [.titled, .closable, .resizable, .fullSizeContentView, .nonactivatingPanel],
                            backing: .buffered, defer: false)
            p.title = "Notes"
            p.titleVisibility = .hidden
            p.titlebarAppearsTransparent = true
            p.appearance = NSAppearance(named: .darkAqua)
            p.isReleasedWhenClosed = false
            p.hidesOnDeactivate = false
            p.level = .floating
            p.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
            p.contentViewController = NSHostingController(rootView: NotesView(notes: notes, record: record))
            p.setContentSize(NSSize(width: 360, height: 480))
            p.center()
            p.setFrameAutosaveName("Notes")
            panel = p
        }
        panel?.makeKeyAndOrderFront(nil)
    }
}
