import SwiftUI
import AppIntents

/// Zone « texte » d'une ligne de widget : ouvre l'app sur la tâche (le rond, lui, la termine).
struct OpenTaskArea<Content: View>: View {
    let taskID: String
    let small: Bool
    @ViewBuilder let content: Content

    var body: some View {
        if small {
            Button(intent: OpenTaskIntent(taskID: taskID)) { content.contentShape(Rectangle()) }.buttonStyle(.plain)
        } else {
            Link(destination: TaskLink.url(taskID)) { content.contentShape(Rectangle()) }
        }
    }
}
