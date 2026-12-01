import SwiftUI

struct RootView: View {
    @EnvironmentObject var store: TaskStore
    @State private var showSettings = false
    @State private var columns = NavigationSplitViewVisibility.all

    var body: some View {
        Group {
            if store.mode == .none {
                OnboardingView()
            } else {
                split
            }
        }
        .overlay(alignment: .top) {
            if let b = store.banner { BannerView(text: b).onTapGesture { store.banner = nil } }
        }
        .animation(.snappy, value: store.banner)
        .tint(Theme.accent)
        .onOpenURL { url in      // prio://smart/favorites, prio://smart/p1 …
            guard url.scheme == "prio", url.host == "smart", let s = SmartList(rawValue: url.lastPathComponent) else { return }
            store.selection = .smart(s)
        }
        #if os(iOS)
        .sheet(isPresented: $showSettings) { NavigationStack { SettingsView().toolbar { ToolbarItem(placement: .confirmationAction) { Button("OK") { showSettings = false } } } } }
        #endif
    }

    private var split: some View {
        NavigationSplitView(columnVisibility: $columns) {
            #if os(iOS)
            SidebarView(showSettings: $showSettings)
            #else
            SidebarView()
            #endif
        } content: {
            TaskListView()
                .navigationSplitViewColumnWidth(min: 340, ideal: 440, max: 620)
        } detail: {
            if let id = store.selectedTaskID { TaskDetailView(taskID: id) } else { TaskDetailView.ContentUnavailable() }
        }
        .onChange(of: store.selection) { _, _ in store.selectedTaskID = nil }
    }
}
