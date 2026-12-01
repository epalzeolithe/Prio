import SwiftUI

/// Barre de saisie rapide : "Appeler Paul demain 15h p1 ! #Travail"
struct QuickAddBar: View {
    @EnvironmentObject var store: TaskStore
    @State private var text = ""
    @State private var priority: Priority?
    @State private var favorite = false
    @FocusState private var focused: Bool

    private var parsed: ParsedTask { QuickAddParser.parse(text) }
    private var effectivePriority: Priority? { parsed.priority ?? priority }
    private var effectiveFavorite: Bool { parsed.favorite || favorite }
    private var showChips: Bool { !text.isEmpty && (parsed.hasMetadata || priority != nil || favorite) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if showChips { chips.transition(.move(edge: .bottom).combined(with: .opacity)) }
            HStack(spacing: 10) {
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 22)).foregroundStyle(Theme.gradient)
                TextField("Nouvelle tâche…  (ex : Appeler Paul demain 15h p1 !)", text: $text)
                    .textFieldStyle(.plain)
                    .focused($focused)
                    .onSubmit(submit)
                    .submitLabel(.done)
                optionsMenu
                Button(action: submit) {
                    Image(systemName: "arrow.up.circle.fill").font(.system(size: 26))
                        .foregroundStyle(text.trimmingCharacters(in: .whitespaces).isEmpty ? AnyShapeStyle(.tertiary) : AnyShapeStyle(Theme.gradient))
                }
                .buttonStyle(.plain)
                .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
                .keyboardShortcut(.return, modifiers: .command)
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .glassEffect(.regular, in: .rect(cornerRadius: 22))
        }
        .padding(.horizontal, 12).padding(.bottom, 8).padding(.top, 4)
        .animation(.snappy, value: showChips)
        .onChange(of: store.focusQuickAdd) { _, _ in focused = true }
    }

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                if let p = effectivePriority { Chip(text: p.label + " " + p.name, symbol: "flag.fill", tint: p.color, filled: true) }
                if effectiveFavorite { Chip(text: "Favori", symbol: "star.fill", tint: Theme.favorite, filled: true) }
                if let d = parsed.due {
                    Chip(text: Theme.dueText(d) + (parsed.reminder.map { " · " + $0.formatted(date: .omitted, time: .shortened) } ?? ""),
                         symbol: "calendar", tint: .blue)
                }
                if let r = parsed.recurrence { Chip(text: r.label, symbol: "repeat", tint: .teal) }
                if let h = parsed.listHint {
                    let id = QuickAddParser.resolveList(hint: h, lists: store.lists, fallback: nil)
                    Chip(text: id.flatMap { store.list($0)?.name } ?? "#\(h)", symbol: "list.bullet", tint: .purple)
                }
            }
            .padding(.horizontal, 4)
        }
    }

    private var optionsMenu: some View {
        Menu {
            ForEach(Priority.allCases) { p in
                Button { priority = (priority == p) ? nil : p } label: {
                    Label("\(p.label) · \(p.name)", systemImage: priority == p ? "checkmark" : "flag")
                }
            }
            Divider()
            Button { favorite.toggle() } label: { Label("Favori", systemImage: favorite ? "star.fill" : "star") }
        } label: {
            Image(systemName: effectivePriority != nil || effectiveFavorite ? "flag.fill" : "flag")
                .font(.system(size: 17))
                .foregroundStyle(effectivePriority?.color ?? (effectiveFavorite ? Theme.favorite : .secondary))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    private func submit() {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        withAnimation(.snappy) {
            if let created = store.add(text: t, priority: priority, favorite: favorite) {
                _ = created
            } else {
                store.banner = "Aucune liste disponible pour créer la tâche."
            }
        }
        text = ""; priority = nil; favorite = false
        focused = true
    }
}
