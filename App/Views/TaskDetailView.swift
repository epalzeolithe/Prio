import SwiftUI

struct TaskDetailView: View {
    @EnvironmentObject var store: TaskStore
    let taskID: String

    var body: some View {
        if let t = store.task(taskID) {
            TaskEditor(task: t).id(taskID)
        } else {
            ContentUnavailable()
        }
    }

    struct ContentUnavailable: View {
        var body: some View {
            ContentUnavailableView("Aucune tâche sélectionnée", systemImage: "checklist", description: Text("Choisissez une tâche pour la modifier."))
        }
    }
}

private struct TaskEditor: View {
    @EnvironmentObject var store: TaskStore
    @State private var draft: TodoTask
    @State private var newStep = ""
    @FocusState private var focus: Field?
    enum Field: Hashable { case title, notes, step }

    init(task: TodoTask) { _draft = State(initialValue: task) }

    private func bind<V>(_ kp: WritableKeyPath<TodoTask, V>) -> Binding<V> {
        Binding(get: { draft[keyPath: kp] }, set: { draft[keyPath: kp] = $0; commit() })
    }
    private func commit() { store.update(draft) }

    var body: some View {
        Form {
            titleSection
            prioritySection
            dateSection
            stepsSection
            Section("Notes") {
                TextEditor(text: $draft.notes)
                    .focused($focus, equals: .notes)
                    .frame(minHeight: 90)
                    .scrollContentBackground(.hidden)
            }
            Section("Liste") {
                Picker("Liste", selection: bind(\.listID)) { ForEach(store.lists) { Text($0.name).tag($0.id) } }
            }
            Section {
                if let c = draft.createdAt { LabeledContent("Créée", value: c.formatted(date: .abbreviated, time: .shortened)) }
                if let m = draft.modifiedAt { LabeledContent("Modifiée", value: m.formatted(date: .abbreviated, time: .shortened)) }
                if let c = draft.completedAt, draft.isCompleted { LabeledContent("Terminée", value: c.formatted(date: .abbreviated, time: .shortened)) }
                Button("Supprimer la tâche", role: .destructive) { store.delete(draft) }
            }
            .font(.callout)
        }
        .formStyle(.grouped)
        .navigationTitle("Détails")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .task { await store.loadSteps(for: draft) }
        .onChange(of: focus) { old, new in if old != nil && new != old { commit() } }
        .onDisappear { commit() }
        .onChange(of: store.task(draft.id)) { _, new in
            if let new, focus == nil, new != draft { draft = new }
        }
    }

    // MARK: Sections

    private var titleSection: some View {
        Section {
            HStack(alignment: .top, spacing: 12) {
                Button { draft.isCompleted.toggle(); commit() } label: {
                    CheckCircle(done: draft.isCompleted, tint: draft.priority.map(\.color) ?? Theme.accent, size: 28)
                }.buttonStyle(.plain)
                TextField("Titre", text: $draft.title, axis: .vertical)
                    .font(.title3.weight(.semibold))
                    .focused($focus, equals: .title)
                    .onSubmit { commit() }
                Button { draft.isFavorite.toggle(); commit() } label: {
                    Image(systemName: draft.isFavorite ? "star.fill" : "star").font(.title3)
                        .foregroundStyle(draft.isFavorite ? Theme.favorite : .secondary)
                        .symbolEffect(.bounce, value: draft.isFavorite)
                }.buttonStyle(.plain)
            }
        }
    }

    private var prioritySection: some View {
        Section("Priorité") {
            HStack(spacing: 8) {
                priorityButton(nil)
                ForEach(Priority.allCases) { priorityButton($0) }
            }
            .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
        }
    }

    private func priorityButton(_ p: Priority?) -> some View {
        let selected = draft.priority == p
        let tint = p?.color ?? Color.secondary
        return Button {
            withAnimation(.snappy) { draft.priority = p; commit() }
        } label: {
            VStack(spacing: 3) {
                Image(systemName: p == nil ? "minus" : "flag.fill").font(.system(size: 15, weight: .bold))
                Text(p?.label ?? "À trier").font(.caption.weight(.bold))
            }
            .frame(maxWidth: .infinity).padding(.vertical, 9)
            .foregroundStyle(selected ? Color.white : tint)
            .background(selected ? AnyShapeStyle(tint.gradient) : AnyShapeStyle(tint.opacity(0.13)), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var dateSection: some View {
        Section("Échéance & rappel") {
            Toggle(isOn: Binding(get: { draft.due != nil }, set: { draft.due = $0 ? Date().startOfDay : nil; if !$0 { draft.recurrence = nil }; commit() })) {
                Label("Échéance", systemImage: "calendar").foregroundStyle(.primary)
            }
            if draft.due != nil {
                DatePicker("Date", selection: Binding(get: { draft.due ?? Date() }, set: { draft.due = $0.startOfDay; commit() }), displayedComponents: .date)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        quick("Aujourd'hui", Date())
                        quick("Demain", Date().adding(days: 1))
                        quick("Ce week-end", TaskActions.nextWeekend())
                        quick("Lundi", TaskActions.nextMonday())
                        quick("+1 semaine", Date().adding(days: 7))
                    }
                }
                Picker(selection: Binding(get: { draft.recurrence }, set: { draft.recurrence = $0; commit() })) {
                    Text("Jamais").tag(Recurrence?.none)
                    ForEach(Recurrence.allCases) { Text($0.label).tag(Recurrence?.some($0)) }
                } label: { Label("Répéter", systemImage: "repeat") }
            }
            Toggle(isOn: Binding(get: { draft.reminder != nil }, set: {
                draft.reminder = $0 ? Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: draft.due ?? Date().adding(days: 1)) : nil
                commit()
            })) { Label("Rappel", systemImage: "bell").foregroundStyle(.primary) }
            if let r = draft.reminder {
                DatePicker("Rappel le", selection: Binding(get: { r }, set: { draft.reminder = $0; commit() }))
            }
        }
    }

    private func quick(_ label: String, _ date: Date) -> some View {
        Button { withAnimation(.snappy) { draft.due = date.startOfDay; commit() } } label: {
            Chip(text: label, tint: .blue, filled: draft.due.map { Calendar.current.isDate($0, inSameDayAs: date) } ?? false)
        }.buttonStyle(.plain)
    }

    private var stepsSection: some View {
        Section("Étapes") {
            ForEach($draft.steps) { $step in
                HStack(spacing: 10) {
                    Button { step.isChecked.toggle(); commit() } label: {
                        Image(systemName: step.isChecked ? "checkmark.circle.fill" : "circle")
                            .font(.title3).foregroundStyle(step.isChecked ? Theme.accent : .secondary)
                    }.buttonStyle(.plain)
                    TextField("Étape", text: $step.title)
                        .strikethrough(step.isChecked).foregroundStyle(step.isChecked ? .secondary : .primary)
                        .onSubmit { commit() }
                }
            }
            .onDelete { draft.steps.remove(atOffsets: $0); commit() }
            HStack(spacing: 10) {
                Image(systemName: "plus.circle").font(.title3).foregroundStyle(Theme.accent)
                TextField("Ajouter une étape", text: $newStep)
                    .focused($focus, equals: .step)
                    .onSubmit {
                        let t = newStep.trimmingCharacters(in: .whitespaces)
                        guard !t.isEmpty else { return }
                        draft.steps.append(TodoStep(id: "local-" + UUID().uuidString, title: t))
                        newStep = ""; commit(); focus = .step
                    }
            }
        }
    }
}
