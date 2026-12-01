import Foundation

/// Source de tâches : Microsoft Graph (réel) ou démo locale.
protocol TodoBackend: AnyObject {
    func fetchLists() async throws -> [TodoList]
    func fetchTasks(list: TodoList, completed: Bool) async throws -> [TodoTask]
    func fetchSteps(task: TodoTask) async throws -> [TodoStep]
    func create(_ task: TodoTask) async throws -> TodoTask
    /// Envoie uniquement les différences entre `old` et `new`.
    func update(old: TodoTask, new: TodoTask) async throws -> TodoTask
    func delete(_ task: TodoTask) async throws
    func createList(name: String) async throws -> TodoList
    func renameList(_ list: TodoList, to name: String) async throws
    func deleteList(_ list: TodoList) async throws
}

struct BackendError: LocalizedError {
    var message: String
    var errorDescription: String? { message }
}
