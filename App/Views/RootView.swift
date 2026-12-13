import SwiftUI

struct RootView: View {
    @EnvironmentObject var store: TaskStore
    @State private var showSettings = false
    @State private var columns = NavigationSplitViewVisibility.all
    @State private var width: CGFloat = 0
    @State private var height: CGFloat = 0
    @AppStorage("board") private var board = false

    /// Tableau en colonnes : Mac, ou iPad en paysage (en portrait, on revient à la liste).
    private var boardAvailable: Bool {
        #if os(iOS)
        UIDevice.current.userInterfaceIdiom == .pad && width >= 1000 && width > height
        #else
        width >= 900
        #endif
    }

    /// Sur iPad large (paysage), la colonne centrale prend la place pour ne laisser
    /// qu'environ 340 pt au détail (barre latérale : 320 pt).
    private var listIdealWidth: CGFloat {
        #if os(iOS)
        max(440, width - 320 - 340)
        #else
        440
        #endif
    }

    var body: some View {
        Group {
            if store.mode == .none {
                OnboardingView()
            } else {
                Group {
                    if board && boardAvailable && store.selection == .smart(.all) { boardSplit } else { split }
                }
                .environment(\.boardAvailable, boardAvailable)
                .onChange(of: store.selection) { _, _ in store.selectedTaskID = nil }
                .onGeometryChange(for: CGSize.self) { $0.size } action: { width = $0.width; height = $0.height }
            }
        }
        .overlay(alignment: .top) {
            if let b = store.banner { BannerView(text: b).onTapGesture { store.banner = nil } }
        }
        .animation(.snappy, value: store.banner)
        .tint(Theme.accent)
        .onAppear(perform: openRequestedTask)
        .onReceive(NotificationCenter.default.publisher(for: OpenTaskIntent.requested).receive(on: RunLoop.main)) { _ in openRequestedTask() }
        .onOpenURL { url in      // prio://task?id=…, prio://smart/p1, prio://add/p1 (widgets)
            if let id = TaskLink.taskID(from: url) { return store.open(taskID: id) }
            guard url.scheme == "prio", let s = SmartList(rawValue: url.lastPathComponent) else { return }
            switch url.host {
            case "smart": store.selection = .smart(s)
            case "add":
                store.selection = .smart(s)
                // Laisse la barre de saisie apparaître (lancement à froid) avant de lui donner le focus.
                Task { try? await Task.sleep(for: .milliseconds(500)); store.focusQuickAdd += 1 }
            default: break
            }
        }
        #if os(iOS)
        .sheet(isPresented: $showSettings) { NavigationStack { SettingsView().toolbar { ToolbarItem(placement: .confirmationAction) { Button("OK") { showSettings = false } } } } }
        #endif
    }

    private func openRequestedTask() {
        if let id = OpenTaskIntent.takeRequest() { store.open(taskID: id) }
    }

    @ViewBuilder private var sidebar: some View {
        #if os(iOS)
        SidebarView(showSettings: $showSettings)
        #else
        SidebarView()
        #endif
    }

    /// Le tableau occupe la liste et le détail ; une tâche touchée s'ouvre en feuille.
    private var boardSplit: some View {
        NavigationSplitView(columnVisibility: $columns) {
            sidebar
        } detail: {
            BoardView()
        }
    }

    private var split: some View {
        NavigationSplitView(columnVisibility: $columns) {
            sidebar
        } content: {
            TaskListView()
                .navigationSplitViewColumnWidth(min: 340, ideal: listIdealWidth, max: max(620, listIdealWidth))
        } detail: {
            if let id = store.selectedTaskID { TaskDetailView(taskID: id) } else { TaskDetailView.ContentUnavailable() }
        }
    }
}
