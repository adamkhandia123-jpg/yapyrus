import SwiftUI

enum Page: String, CaseIterable {
    case home = "Home", words = "Words", files = "Files", settings = "Settings"

    var index: Double { Double(Self.allCases.firstIndex(of: self)!) }
    var symbol: String {
        switch self {
        case .home: "square.grid.2x2"
        case .words: "character.book.closed"
        case .files: "waveform"
        case .settings: "slider.horizontal.3"
        }
    }
}

@MainActor @Observable
final class Navigator {
    var page = Page.home
    /// Goes up each time the window opens, which sets off the dial.
    var openings = 0
}

struct MainView: View {
    let navigator: Navigator
    let store: StatsStore
    let setup: Setup
    let history: History
    let words: Words
    let files: FileTranscriber
    let notes: Notes
    let openNotes: () -> Void
    @State private var position = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                ForEach(Page.allCases, id: \.self) { page in
                    let away = page.index - position
                    ScrollView {
                        content(of: page)
                            .padding(.horizontal, 24).padding(.top, 40).padding(.bottom, 100)
                            .frame(maxWidth: 1040)
                            .frame(maxWidth: .infinity)
                    }
                    .scrollIndicators(.never)
                    .frame(width: geo.size.width, height: geo.size.height)
                    .opacity(1 - 0.75 * min(1, abs(away)))
                    .offset(x: away * geo.size.width)
                    .disabled(navigator.page != page && abs(away) > 0.99)
                    .accessibilityHidden(navigator.page != page)
                }
                LinearGradient(colors: [Theme.ink.opacity(0), Theme.ink], startPoint: .top, endPoint: .bottom)
                    .frame(height: 110).allowsHitTesting(false)
                Dock(position: $position) { navigator.page = $0; settle() }
                    .padding(.bottom, 20)
            }
            .clipped()
        }
        .ignoresSafeArea(edges: .top)
        .foregroundStyle(.white)
        .frame(minWidth: 860, minHeight: 600)
        .background(Theme.ink)
        .environment(\.colorScheme, .dark)
        .onChange(of: navigator.page) { settle() }
        .onAppear { position = navigator.page.index }
    }

    private func settle() {
        withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.42, dampingFraction: 0.8)) {
            position = navigator.page.index
        }
    }

    @ViewBuilder private func content(of page: Page) -> some View {
        switch page {
        case .home: HomePage(store: store, setup: setup, history: history, active: navigator.page == .home, openings: navigator.openings, openNotes: openNotes)
        case .words: WordsPage(words: words)
        case .files: FilesPage(files: files, notes: notes)
        case .settings: SettingsPage()
        }
    }
}
