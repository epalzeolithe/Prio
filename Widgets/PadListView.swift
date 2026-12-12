import SwiftUI
import WidgetKit
import AppIntents
#if os(iOS)
import UIKit
#endif

/// Présentation iPad des widgets, calquée sur celle de Microsoft To Do :
/// bandeau coloré avec « + », grande police, une tâche par ligne séparée par un filet.
struct PadTaskList: View {
    @Environment(\.widgetContentMargins) private var margins
    @Environment(\.widgetRenderingMode) private var renderingMode

    let family: WidgetFamily
    let title: String
    let symbol: String
    let tint: Color
    /// Cible du « + » (ex. "prio://add/p1"). Les widgets de petite taille n'acceptent pas de lien.
    let addURL: String
    let tasks: [WidgetTask]
    let signedIn: Bool
    let emptyText: String
    var showsPriority = false          // préfixe « P1 » devant le titre

    static var isPad: Bool {
        #if os(iOS)
        UIDevice.current.userInterfaceIdiom == .pad
        #else
        false
        #endif
    }

    private var small: Bool { family == .systemSmall }
    private var low: Bool { small || family == .systemMedium }
    private var columns: Int { family == .systemExtraLarge ? 2 : 1 }
    private var rowHeight: CGFloat { low ? 31 : 36 }
    private var fontSize: CGFloat { small ? 15 : 17 }
    private var side: CGFloat { small ? 11 : 14 }

    var body: some View {
        VStack(spacing: 0) {
            header
            if !signedIn {
                message("Ouvrez Prio pour vous connecter.")
            } else if tasks.isEmpty {
                message(emptyText)
            } else {
                // Autant de lignes que la hauteur réelle du widget le permet.
                ViewThatFits(in: .vertical) {
                    ForEach(Array(stride(from: 10, through: 1, by: -1)), id: \.self) { list($0) }
                }
                .frame(maxHeight: .infinity, alignment: .top)
            }
        }
        // Le bandeau va jusqu'aux bords : on annule les marges du système.
        .padding(EdgeInsets(top: -margins.top, leading: -margins.leading, bottom: -margins.bottom, trailing: -margins.trailing))
    }

    private var header: some View {
        // En mode teinté, un aplat rendrait le texte illisible.
        let filled = renderingMode == .fullColor
        return HStack(spacing: 8) {
            Image(systemName: symbol)
            Text(title).lineLimit(1)
            Spacer(minLength: 0)
            if small {
                Text("\(tasks.count)")
            } else if let url = URL(string: addURL) {
                Link(destination: url) {
                    Image(systemName: "plus").font(.system(size: 22, weight: .regular))
                        .frame(width: 36, height: 32, alignment: .trailing).contentShape(Rectangle())
                }
                .accessibilityLabel("Ajouter une tâche")
            }
        }
        .font(.system(size: small ? 16 : 18, weight: .semibold))
        .foregroundStyle(filled ? Color.white : Color.primary)
        .padding(.horizontal, side)
        .frame(height: low ? 36 : 42)
        .background(filled ? tint : Color.clear)
    }

    private func message(_ text: String) -> some View {
        Text(text).font(.system(size: 15)).foregroundStyle(.secondary).multilineTextAlignment(.center)
            .padding(side).frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func list(_ rows: Int) -> some View {
        let shown = Array(tasks.prefix(rows * columns))
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 0) {
                ForEach(0..<columns, id: \.self) { c in
                    let part = Array(shown.dropFirst(c * rows).prefix(rows))
                    VStack(spacing: 0) {
                        ForEach(Array(part.enumerated()), id: \.element.id) { i, t in
                            row(t, separator: i < part.count - 1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .top)
                }
            }
            if tasks.count > shown.count {
                Text("\(tasks.count - shown.count) autre\(tasks.count - shown.count > 1 ? "s" : "")")
                    .font(.system(size: 14)).foregroundStyle(.secondary)
                    .padding(.leading, side + 33).padding(.top, 3).padding(.bottom, 6)
            }
        }
    }

    /// Le rond termine la tâche ; le texte ouvre l'app sur elle.
    private func row(_ t: WidgetTask, separator: Bool) -> some View {
        HStack(spacing: 3) {
            Button(intent: CompleteTaskIntent(taskID: t.id, listID: t.listID)) {
                Circle()
                    .strokeBorder(t.isOverdue ? Priority.p1.color : Color.secondary.opacity(0.45), lineWidth: 1.5)
                    .frame(width: 20, height: 20)
                    .frame(width: 30, height: rowHeight, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Terminer \(t.title)")
            OpenTaskArea(taskID: t.id, small: small) {
                Text(showsPriority ? TitleCodec.compose(priority: t.priorityValue, title: t.title) : t.title)
                    .font(.system(size: fontSize)).foregroundStyle(Color.primary).lineLimit(1)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
            .overlay(alignment: .bottom) { if separator { Divider() } }
        }
        .frame(height: rowHeight)
        .invalidatableContent()
        .padding(.horizontal, side)
    }
}
