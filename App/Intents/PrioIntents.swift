import AppIntents

/// « Dis Siri, ajoute une tâche dans Prio » — fonctionne aussi depuis CarPlay.
struct AddTaskIntent: AppIntent {
    static var title: LocalizedStringResource = "Ajouter une tâche"
    static var description = IntentDescription("Ajoute une tâche. Vous pouvez préciser priorité, date et liste : « Appeler Paul demain 15h p1 ».")
    static var openAppWhenRun = false

    @Parameter(title: "Tâche", requestValueDialog: "Quelle tâche voulez-vous ajouter ?")
    var text: String

    static var parameterSummary: some ParameterSummary { Summary("Ajouter \(\.$text)") }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let p = QuickAddParser.parse(text)
        let now = await QuickActions.add(text: text)
        var said = "C'est noté : \(p.title)"
        if let pr = p.priority { said += ", priorité \(pr.rawValue)" }
        if let d = p.due { said += ", pour \(Theme.dueText(d).lowercased())" }
        return .result(dialog: IntentDialog(stringLiteral: now ? said + "." : said + ". Je la synchroniserai à l'ouverture de l'app."))
    }
}

/// « Dis Siri, mes priorités dans Prio »
struct ReadPrioritiesIntent: AppIntent {
    static var title: LocalizedStringResource = "Lire mes priorités"
    static var description = IntentDescription("Lit à voix haute vos tâches P1 et vos favoris.")

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let tasks = SnapshotStore.load().tasks
        let top = tasks.filter { $0.priority == 1 }.prefix(3) + tasks.filter { $0.priority != 1 && $0.favorite }.prefix(2)
        guard !top.isEmpty else { return .result(dialog: "Aucune tâche prioritaire. Profitez-en !") }
        let lines = top.map { ($0.priority == 1 ? "Urgent : " : "") + $0.title }.joined(separator: ". ")
        return .result(dialog: IntentDialog(stringLiteral: "Vos priorités : " + lines))
    }
}

/// « Termine *appeler le garage* dans Prio »
struct FinishTaskIntent: AppIntent {
    static var title: LocalizedStringResource = "Terminer une tâche"
    static var description = IntentDescription("Marque une tâche comme terminée.")
    @Parameter(title: "Tâche", requestValueDialog: "Quelle tâche voulez-vous terminer ?") var task: TaskEntity
    static var parameterSummary: some ParameterSummary { Summary("Terminer \(\.$task)") }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        await QuickActions.complete(taskID: task.id, listID: task.listID)
        return .result(dialog: "C'est fait : \(task.title) est terminée.")
    }
}

/// « Mets *envoyer la facture* en priorité 1 dans Prio »
struct SetPriorityIntent: AppIntent {
    static var title: LocalizedStringResource = "Changer la priorité"
    static var description = IntentDescription("Définit la priorité P1, P2 ou P3 d'une tâche, ou la retire.")
    @Parameter(title: "Tâche", requestValueDialog: "Quelle tâche ?") var task: TaskEntity
    @Parameter(title: "Priorité", requestValueDialog: "Quelle priorité : 1, 2 ou 3 ?") var priority: PriorityOption
    static var parameterSummary: some ParameterSummary { Summary("Mettre \(\.$task) en \(\.$priority)") }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        await QuickActions.patch(taskID: task.id, listID: task.listID, field: .priority(priority.value))
        let said = priority.value.map { "en priorité \($0)" } ?? "à trier"
        return .result(dialog: "\(task.title) est maintenant \(said).")
    }
}

/// « Ajoute *appeler le garage* aux favoris dans Prio »
struct FavoriteTaskIntent: AppIntent {
    static var title: LocalizedStringResource = "Ajouter aux favoris"
    static var description = IntentDescription("Ajoute une tâche aux favoris, ou l'en retire.")
    @Parameter(title: "Tâche", requestValueDialog: "Quelle tâche ?") var task: TaskEntity
    @Parameter(title: "Favori", default: true) var favorite: Bool
    static var parameterSummary: some ParameterSummary { Summary("Favori : \(\.$task)") { \.$favorite } }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        await QuickActions.patch(taskID: task.id, listID: task.listID, field: .favorite(favorite))
        return .result(dialog: favorite ? "\(task.title) est dans vos favoris." : "\(task.title) n'est plus dans vos favoris.")
    }
}

/// « Reporte *relire le contrat* à demain dans Prio »
struct RescheduleTaskIntent: AppIntent {
    static var title: LocalizedStringResource = "Reporter une tâche"
    static var description = IntentDescription("Change l'échéance d'une tâche.")
    @Parameter(title: "Tâche", requestValueDialog: "Quelle tâche ?") var task: TaskEntity
    @Parameter(title: "Date", requestValueDialog: "Pour quand ?") var date: Date
    static var parameterSummary: some ParameterSummary { Summary("Reporter \(\.$task) au \(\.$date)") }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let day = date.startOfDay
        await QuickActions.patch(taskID: task.id, listID: task.listID, field: .due(day))
        return .result(dialog: "\(task.title) est reportée à \(Theme.dueText(day).lowercased()).")
    }
}

struct PrioShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: AddTaskIntent(), phrases: [
            "Ajoute une tâche dans \(.applicationName)",
            "Nouvelle tâche dans \(.applicationName)",
            "Ajouter une tâche dans \(.applicationName)",
            "Ajoute une tâche à \(.applicationName)",
            "Crée une tâche dans \(.applicationName)",
            "Add a task in \(.applicationName)",
        ], shortTitle: "Ajouter une tâche", systemImageName: "plus.circle.fill")
        AppShortcut(intent: ReadPrioritiesIntent(), phrases: [
            "Mes priorités dans \(.applicationName)",
            "Lis mes priorités avec \(.applicationName)",
            "My priorities in \(.applicationName)",
        ], shortTitle: "Mes priorités", systemImageName: "flag.fill")
        AppShortcut(intent: FinishTaskIntent(), phrases: [
            "Termine \(\.$task) dans \(.applicationName)",
            "Marque \(\.$task) comme terminée dans \(.applicationName)",
            "Complete \(\.$task) in \(.applicationName)",
        ], shortTitle: "Terminer une tâche", systemImageName: "checkmark.circle.fill")
        AppShortcut(intent: SetPriorityIntent(), phrases: [
            "Change la priorité de \(\.$task) dans \(.applicationName)",
            "Mets \(\.$task) en priorité dans \(.applicationName)",
            "Set priority of \(\.$task) in \(.applicationName)",
        ], shortTitle: "Changer la priorité", systemImageName: "flag.fill")
        AppShortcut(intent: FavoriteTaskIntent(), phrases: [
            "Ajoute \(\.$task) aux favoris dans \(.applicationName)",
            "Favori \(\.$task) dans \(.applicationName)",
        ], shortTitle: "Ajouter aux favoris", systemImageName: "star.fill")
        AppShortcut(intent: RescheduleTaskIntent(), phrases: [
            "Reporte \(\.$task) dans \(.applicationName)",
            "Change l'échéance de \(\.$task) dans \(.applicationName)",
        ], shortTitle: "Reporter une tâche", systemImageName: "calendar.badge.clock")
    }
}
