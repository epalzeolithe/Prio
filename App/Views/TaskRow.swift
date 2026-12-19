import SwiftUI

struct TaskRow: View {
    @EnvironmentObject var store: TaskStore
    let task: TodoTask
    var showList = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Button { withAnimation(.snappy) { store.toggleCompleted(task) } } label: {
                CheckCircle(done: task.isCompleted, tint: task.priority.map(\.color) ?? Theme.accent)
                    .padding(.top, 1)
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.success, trigger: task.isCompleted)

            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    if let p = task.priority { PriorityBadge(priority: p) }
                    InlineTitle(task: task, font: .body.weight(task.priority == .p1 ? .semibold : .regular))
                        .strikethrough(task.isCompleted)
                        .foregroundStyle(task.isCompleted ? .secondary : .primary)
                }
                meta
            }
            Spacer(minLength: 4)

            Button { withAnimation(.snappy) { store.toggleFavorite(task) } } label: {
                Image(systemName: task.isFavorite ? "star.fill" : "star")
                    .font(.system(size: 17))
                    .foregroundStyle(task.isFavorite ? Theme.favorite : Color.secondary.opacity(0.45))
                    .symbolEffect(.bounce, value: task.isFavorite)
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { store.editingTitleID = task.id }
        .opacity(task.isLocalOnly ? 0.75 : 1)
    }

    /// Nom de la liste, sauf pour la liste par défaut (« Tâches ») : toujours la même, il n'apprend rien.
    private var listName: String? {
        guard showList, let l = store.list(task.listID), !l.isDefault else { return nil }
        return l.name
    }

    @ViewBuilder private var meta: some View {
        let hasMeta = task.due != nil || task.recurrence != nil || !task.steps.isEmpty || !task.notes.isEmpty || listName != nil
        if hasMeta {
            HStack(spacing: 10) {
                if let due = task.due {
                    Label(Theme.dueText(due) + timeSuffix, systemImage: "calendar")
                        .foregroundStyle(task.isOverdue ? Color.red : (task.isDueToday ? Color.blue : Color.secondary))
                }
                if task.recurrence != nil { Image(systemName: "repeat") }
                if !task.steps.isEmpty { Label("\(task.stepsDone)/\(task.steps.count)", systemImage: "checklist") }
                if !task.notes.isEmpty { Image(systemName: "note.text") }
                if let name = listName { Label(name, systemImage: "list.bullet") }
            }
            .font(.caption)
            .labelStyle(.titleAndIcon)
            .foregroundStyle(.secondary)
        }
    }

    private var timeSuffix: String {
        guard let r = task.reminder, let d = task.due, Calendar.current.isDate(r, inSameDayAs: d) else { return "" }
        return " · " + r.formatted(date: .omitted, time: .shortened)
    }
}

// MARK: - Menu contextuel / actions

struct TaskActions: View {
    @EnvironmentObject var store: TaskStore
    let task: TodoTask

    var body: some View {
        Button { store.editingTitleID = task.id } label: { Label("Renommer", systemImage: "pencil") }
        Button { store.toggleCompleted(task) } label: {
            Label(task.isCompleted ? "Marquer non terminée" : "Terminer", systemImage: task.isCompleted ? "arrow.uturn.backward.circle" : "checkmark.circle")
        }
        Button { store.toggleFavorite(task) } label: {
            Label(task.isFavorite ? "Retirer des favoris" : "Ajouter aux favoris", systemImage: task.isFavorite ? "star.slash" : "star")
        }
        Menu {
            ForEach(Priority.allCases) { p in
                Button { store.setPriority(task, p) } label: {
                    Label("\(p.label) · \(p.name)", systemImage: task.priority == p ? "checkmark" : "flag")
                }
            }
            if task.priority != nil { Button("Remettre à trier") { store.setPriority(task, task.priority) } }
        } label: { Label("Priorité", systemImage: "flag") }

        Menu {
            Button("Aujourd'hui") { store.setDue(task, Date()) }
            Button("Demain") { store.setDue(task, Date().adding(days: 1)) }
            Button("Ce week-end") { store.setDue(task, Self.nextWeekend()) }
            Button("Lundi prochain") { store.setDue(task, Self.nextMonday()) }
            if task.due != nil { Divider(); Button("Retirer l'échéance", role: .destructive) { store.setDue(task, nil) } }
        } label: { Label("Échéance", systemImage: "calendar") }

        if store.lists.count > 1 {
            Menu {
                ForEach(store.lists) { l in
                    Button(l.name) { store.mutate(task.id) { $0.listID = l.id } }.disabled(l.id == task.listID)
                }
            } label: { Label("Déplacer vers", systemImage: "folder") }
        }
        Divider()
        Button(role: .destructive) { store.delete(task) } label: { Label("Supprimer", systemImage: "trash") }
    }

    static func nextMonday() -> Date {
        let cal = Calendar.current, today = Date().startOfDay
        let wd = cal.component(.weekday, from: today)
        let diff = (9 - wd) % 7
        return today.adding(days: diff == 0 ? 7 : diff)
    }
    static func nextWeekend() -> Date {
        let cal = Calendar.current, today = Date().startOfDay
        let wd = cal.component(.weekday, from: today)
        return today.adding(days: (7 - wd + 7) % 7)
    }
}
