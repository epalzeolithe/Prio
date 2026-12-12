import WidgetKit
import SwiftUI

// MARK: - Entrée & fournisseur

struct P1Entry: TimelineEntry {
    var date: Date
    var tasks: [WidgetTask]
    var signedIn: Bool
    /// Sert à la pile intelligente : le widget remonte quand il y a des P1 en retard ou du jour.
    var relevance: TimelineEntryRelevance? {
        let score = P1Ranking.score(tasks, now: date)
        return TimelineEntryRelevance(score: score, duration: score > 0 ? 3600 : 0)
    }

    static func current(_ now: Date = Date()) -> P1Entry {
        let snap = SnapshotStore.load()
        return P1Entry(date: now, tasks: P1Ranking.urgent(snap.tasks, now: now), signedIn: snap.signedIn)
    }
    static var sample: P1Entry {
        P1Entry(date: Date(), tasks: P1Ranking.urgent(WidgetSnapshot.sample.tasks, now: Date()), signedIn: true)
    }
}

struct P1Provider: TimelineProvider {
    func placeholder(in context: Context) -> P1Entry { .sample }
    func getSnapshot(in context: Context, completion: @escaping (P1Entry) -> Void) {
        if context.isPreview { return completion(.sample) }
        completion(.current())
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<P1Entry>) -> Void) {
        Task {
            await SnapshotRefresher.shared.refresh()
            let now = Date()
            // Au plus tard à minuit : « Aujourd'hui » et « En retard » changent avec le jour.
            let next = min(now.addingTimeInterval(15 * 60), now.startOfDay.adding(days: 1))
            completion(Timeline(entries: [.current(now)], policy: .after(next)))
        }
    }
}

// MARK: - Vue

struct P1WidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: P1Entry

    private var tint: Color { Priority.p1.color }
    private var overdue: Int { entry.tasks.filter { P1Ranking.isOverdue($0, now: entry.date) }.count }

    var body: some View {
        content.widgetURL(URL(string: "prio://smart/p1"))
    }

    @ViewBuilder private var content: some View {
        #if os(iOS)
        switch family {
        case .accessoryInline:
            Label(entry.tasks.first?.title ?? "Aucune P1", systemImage: "flag.fill")
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) { Text("P1").font(.caption2.weight(.bold)); Text("\(entry.tasks.count)").font(.title3.weight(.bold)) }
            }
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Label(overdue > 0 ? "P1 · \(overdue) en retard" : "P1", systemImage: "flag.fill").font(.caption.weight(.bold))
                if entry.tasks.isEmpty { Text("Aucune P1").font(.caption) }
                ForEach(entry.tasks.prefix(2)) { Text($0.title).font(.caption).lineLimit(1) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        default:
            home
        }
        #else
        home
        #endif
    }

    // MARK: Écran d'accueil, bureau, CarPlay

    @ViewBuilder private var home: some View {
        if PadTaskList.isPad {
            PadTaskList(family: family, title: family == .systemSmall ? "P1" : "P1 · Urgentes", symbol: "flag.fill", tint: tint, addURL: "prio://add/p1",
                        tasks: entry.tasks, signedIn: entry.signedIn, emptyText: "Aucune P1")
        } else {
            compact
        }
    }

    private var compact: some View {
        VStack(alignment: .leading, spacing: 6) {
            header
            if !entry.signedIn {
                message("Ouvrez Prio pour vous connecter.", symbol: "person.crop.circle")
            } else if entry.tasks.isEmpty {
                message("Aucune P1", symbol: "checkmark.seal.fill")
            } else {
                // Affiche autant de tâches que la taille réelle du widget le permet.
                ViewThatFits(in: .vertical) {
                    ForEach(Array(stride(from: maxRows, through: 1, by: -1)), id: \.self) { list($0) }
                }
                .frame(maxHeight: .infinity, alignment: .top)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 5) {
            Image(systemName: "flag.fill").foregroundStyle(tint)
            Text(family == .systemSmall ? "P1" : "P1 · Urgentes")
            Spacer(minLength: 0)
            if overdue > 0 && family != .systemSmall {
                Text("\(overdue) en retard").font(.caption.weight(.semibold)).foregroundStyle(tint)
            }
            Text("\(entry.tasks.count)").foregroundStyle(tint)
        }
        .font(.system(size: family == .systemSmall ? 13 : 14, weight: .bold, design: .rounded))
    }

    private func message(_ text: String, symbol: String) -> some View {
        Label(text, systemImage: symbol)
            .font(.system(.footnote, design: .rounded).weight(.semibold)).foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var columns: Int { family == .systemExtraLarge ? 2 : 1 }
    private var maxRows: Int {
        switch family {
        case .systemSmall: return 8
        case .systemMedium: return 6
        case .systemLarge: return 12
        default: return 13
        }
    }

    /// `rows` lignes par colonne, plus le nombre de tâches non affichées.
    private func list(_ rows: Int) -> some View {
        let shown = Array(entry.tasks.prefix(rows * columns))
        return VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .top, spacing: 16) {
                ForEach(0..<columns, id: \.self) { c in
                    VStack(alignment: .leading, spacing: family == .systemSmall || family == .systemMedium ? 1 : 3) {
                        ForEach(shown.dropFirst(c * rows).prefix(rows)) { row($0) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            if entry.tasks.count > shown.count {
                Text("+\(entry.tasks.count - shown.count) autres").font(.caption2.weight(.medium)).foregroundStyle(.secondary)
            }
        }
    }

    /// Le rond termine la tâche ; le texte ouvre l'app sur elle.
    private func row(_ t: WidgetTask) -> some View {
        let late = P1Ranking.isOverdue(t, now: entry.date)
        let small = family == .systemSmall
        let medium = family == .systemMedium   // peu de hauteur : échéance à droite du titre
        let due = t.due.map { (late && !medium ? "En retard · " : "") + Theme.dueText($0) }
        let dueText = due.map { Text($0).font(.system(size: 10)).foregroundStyle(late ? tint : Color.secondary).lineLimit(1) }
        let height: CGFloat = small ? 16 : (medium ? 18 : 25)
        return HStack(spacing: 2) {
            Button(intent: CompleteTaskIntent(taskID: t.id, listID: t.listID)) {
                Circle().strokeBorder(tint, lineWidth: 1.5).frame(width: small ? 11 : 14, height: small ? 11 : 14)
                    .frame(width: small ? 16 : 21, height: height, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Terminer \(t.title)")
            OpenTaskArea(taskID: t.id, small: small) {
                HStack(spacing: 7) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(t.title).font(.system(size: small ? 11 : 12, weight: .medium, design: .rounded))
                            .foregroundStyle(small && late ? tint : Color.primary)
                            .lineLimit(1)
                        if !small && !medium { dueText }
                    }
                    Spacer(minLength: 0)
                    if medium { dueText }
                }
                .frame(minHeight: height)
            }
        }
        .invalidatableContent()
    }
}

// MARK: - Widget

struct P1Widget: Widget {
    private var families: [WidgetFamily] {
        let home: [WidgetFamily] = [.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge]
        #if os(iOS)
        return home + [.accessoryRectangular, .accessoryCircular, .accessoryInline]
        #else
        return home
        #endif
    }

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PrioP1", provider: P1Provider()) { entry in
            P1WidgetView(entry: entry).containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("P1 · Urgentes")
        .description("Vos P1, les plus pressantes d'abord. Le rond termine la tâche, le texte l'ouvre.")
        .supportedFamilies(families)
    }
}
