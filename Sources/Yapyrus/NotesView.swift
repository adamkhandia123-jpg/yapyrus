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

private struct NoteCard: View {
    let note: Note
    let notes: Notes
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Empty note", text: Binding(get: { note.text }, set: { notes.edit(note.id, $0) }), axis: .vertical)
                .textFieldStyle(.plain).font(.system(size: 14))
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
        .padding(14)
        .background(Theme.tile, in: .rect(cornerRadius: 20, style: .continuous))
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
