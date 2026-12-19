import SwiftUI

// MARK: - Badge de priorité

struct PriorityBadge: View {
    let priority: Priority
    var compact = false
    var body: some View {
        Text(priority.label)
            .font(.system(size: compact ? 10 : 11, weight: .heavy, design: .rounded))
            .foregroundStyle(.white)
            .padding(.horizontal, compact ? 5 : 6).padding(.vertical, 1.5)
            .background(priority.color.gradient, in: Capsule())
    }
}

// MARK: - Case à cocher animée

struct CheckCircle: View {
    let done: Bool
    let tint: Color
    var size: CGFloat = 24
    var body: some View {
        ZStack {
            Circle().strokeBorder(done ? tint : tint.opacity(0.75), lineWidth: 2)
            Circle().fill(tint.gradient).scaleEffect(done ? 1 : 0.01).opacity(done ? 1 : 0)
            Image(systemName: "checkmark")
                .font(.system(size: size * 0.46, weight: .heavy))
                .foregroundStyle(.white)
                .scaleEffect(done ? 1 : 0.2).opacity(done ? 1 : 0)
        }
        .frame(width: size, height: size)
        .animation(.spring(response: 0.3, dampingFraction: 0.55), value: done)
        .contentShape(Circle())
    }
}

// MARK: - Puce d'information

struct Chip: View {
    let text: String
    var symbol: String?
    var tint: Color = .secondary
    var filled = false
    var body: some View {
        HStack(spacing: 4) {
            if let symbol { Image(systemName: symbol).font(.system(size: 10, weight: .semibold)) }
            Text(text).font(.caption.weight(.medium))
        }
        .foregroundStyle(filled ? Color.white : tint)
        .padding(.horizontal, 8).padding(.vertical, 3)
        .background(filled ? AnyShapeStyle(tint.gradient) : AnyShapeStyle(tint.opacity(0.14)), in: Capsule())
    }
}

// MARK: - Bandeau d'erreur / info

struct BannerView: View {
    let text: String
    var body: some View {
        Label(text, systemImage: "exclamationmark.triangle.fill")
            .font(.callout.weight(.medium))
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(.regularMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(Color.orange.opacity(0.5)))
            .shadow(color: .black.opacity(0.15), radius: 10, y: 4)
            .padding(.top, 8)
            .transition(.move(edge: .top).combined(with: .opacity))
    }
}

// MARK: - Logo

struct AppLogo: View {
    var size: CGFloat = 84
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.23, style: .continuous).fill(Theme.gradient)
            VStack(spacing: size * 0.06) {
                ForEach(Priority.allCases) { p in
                    HStack(spacing: size * 0.07) {
                        Circle().fill(.white.opacity(0.95)).frame(width: size * 0.12, height: size * 0.12)
                        Capsule().fill(.white.opacity(0.9 - Double(p.rawValue) * 0.18)).frame(width: size * (0.46 - CGFloat(p.rawValue) * 0.07), height: size * 0.075)
                    }
                    .frame(width: size * 0.62, alignment: .leading)
                }
            }
        }
        .frame(width: size, height: size)
        .shadow(color: Theme.accent.opacity(0.35), radius: size * 0.15, y: size * 0.07)
    }
}

// MARK: - Titre modifiable sur place

/// Affiche le titre d'une tâche ; double-clic (ou « Renommer ») le transforme en champ de saisie, sans ouvrir de fenêtre.
struct InlineTitle: View {
    @EnvironmentObject var store: TaskStore
    let task: TodoTask
    var font: Font = .body
    var lineLimit = 3
    @State private var text = ""
    @FocusState private var focused: Bool
    #if os(macOS)
    @State private var monitor: Any?
    #endif

    private var editing: Bool { store.editingTitleID == task.id }

    var body: some View {
        Group {
            if editing {
                TextField("Titre", text: $text, axis: .vertical)
                    .textFieldStyle(.plain)
                    .focused($focused)
                    .lineLimit(1...lineLimit)
                    .onSubmit { finish(save: true) }
                    .onChange(of: focused) { _, on in if !on && editing { finish(save: true) } }
                    #if os(macOS)
                    .onExitCommand { finish(save: false) }
                    #endif
                    .onAppear { text = task.title; focused = true; watchOutsideClicks() }
                    .onDisappear { unwatchOutsideClicks() }
            } else {
                Text(task.title.isEmpty ? "Sans titre" : task.title)
                    .lineLimit(lineLimit)
            }
        }
        .font(font)
    }

    /// Sur Mac, un clic sur une zone non focalisable ne retire pas le focus du champ : on l'intercepte pour quitter l'édition.
    private func watchOutsideClicks() {
        #if os(macOS)
        unwatchOutsideClicks()
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { event in
            let hit = event.window?.contentView?.hitTest(event.locationInWindow)
            if !(hit is NSTextView) && !(hit is NSTextField) { DispatchQueue.main.async { finish(save: true) } }
            return event
        }
        #endif
    }

    private func unwatchOutsideClicks() {
        #if os(macOS)
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        #endif
    }

    private func finish(save: Bool) {
        guard editing else { return }
        unwatchOutsideClicks()
        store.editingTitleID = nil
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if save, !t.isEmpty, t != task.title { store.mutate(task.id) { $0.title = t } }
    }
}
