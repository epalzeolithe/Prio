import WidgetKit
import SwiftUI
import AppIntents

// MARK: - Configuration

enum PriorityLevel: String, AppEnum {
    case all, p1, p2, p3
    static var typeDisplayRepresentation = TypeDisplayRepresentation(name: "Niveau de priorité")
    static var caseDisplayRepresentations: [PriorityLevel: DisplayRepresentation] = [
        .all: "Toutes les priorités", .p1: "P1 · Urgente", .p2: "P2 · Haute", .p3: "P3 · Moyenne",
    ]
    var title: String { self == .all ? "Priorités" : rawValue.uppercased() }
    var tint: Color { Priority(rawValue: Int(rawValue.dropFirst()) ?? 0)?.color ?? Theme.accent }
}

struct PriorityWidgetIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Priorités"
    static var description = IntentDescription("Affiche vos tâches par niveau de priorité.")
    @Parameter(title: "Niveau", default: .p1) var level: PriorityLevel
}

// MARK: - Entrée & fournisseurs

struct PrioEntry: TimelineEntry {
    var date: Date
    var tasks: [WidgetTask]
    var signedIn: Bool
    var level: PriorityLevel = .all
}

private func makeEntry(favoritesOnly: Bool, level: PriorityLevel = .all) -> PrioEntry {
    let snap = SnapshotStore.load()
    var tasks = snap.tasks
    if favoritesOnly { tasks = tasks.filter(\.favorite) }
    else if level == .all { tasks = tasks.filter { $0.priority != nil } }
    else { tasks = tasks.filter { $0.priority == Int(level.rawValue.dropFirst()) } }
    return PrioEntry(date: Date(), tasks: tasks, signedIn: snap.signedIn, level: level)
}

private func makeTimeline(_ e: PrioEntry) -> Timeline<PrioEntry> {
    Timeline(entries: [e], policy: .after(Date().addingTimeInterval(15 * 60)))
}

struct FavoritesProvider: TimelineProvider {
    func placeholder(in context: Context) -> PrioEntry { PrioEntry(date: Date(), tasks: WidgetSnapshot.sample.tasks.filter(\.favorite), signedIn: true) }
    func getSnapshot(in context: Context, completion: @escaping (PrioEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : makeEntry(favoritesOnly: true))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<PrioEntry>) -> Void) {
        completion(makeTimeline(makeEntry(favoritesOnly: true)))
    }
}

struct PriorityProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> PrioEntry { PrioEntry(date: Date(), tasks: WidgetSnapshot.sample.tasks.filter { $0.priority != nil }, signedIn: true) }
    func snapshot(for configuration: PriorityWidgetIntent, in context: Context) async -> PrioEntry {
        context.isPreview ? placeholder(in: context) : makeEntry(favoritesOnly: false, level: configuration.level)
    }
    func timeline(for configuration: PriorityWidgetIntent, in context: Context) async -> Timeline<PrioEntry> {
        makeTimeline(makeEntry(favoritesOnly: false, level: configuration.level))
    }
}

// MARK: - Vues

struct TaskWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: PrioEntry
    let title: String
    let symbol: String
    let tint: Color
    let url: String

    private var limit: Int {
        switch family {
        case .systemSmall: return 3
        case .systemMedium: return 4
        case .systemLarge: return 9
        case .systemExtraLarge: return 12
        default: return 3
        }
    }

    var body: some View {
        Group {
            #if os(iOS)
            switch family {
            case .accessoryInline: inline
            case .accessoryCircular: circular
            case .accessoryRectangular: rectangular
            default: home
            }
            #else
            home
            #endif
        }
        .widgetURL(URL(string: url))
    }

    // MARK: Écran d'accueil / CarPlay

    private var home: some View {
        VStack(alignment: .leading, spacing: family == .systemSmall ? 6 : 8) {
            HStack(spacing: 6) {
                Image(systemName: symbol).foregroundStyle(tint).font(.system(size: family == .systemSmall ? 15 : 17, weight: .bold))
                Text(title).font(.system(size: family == .systemSmall ? 15 : 17, weight: .bold, design: .rounded))
                Spacer(minLength: 0)
                Text("\(entry.tasks.count)").font(.system(size: 15, weight: .heavy, design: .rounded)).foregroundStyle(tint)
            }
            if !entry.signedIn {
                Spacer(); Text("Ouvrez Prio pour vous connecter.").font(.footnote).foregroundStyle(.secondary); Spacer()
            } else if entry.tasks.isEmpty {
                Spacer()
                Label("Rien d'urgent", systemImage: "checkmark.seal.fill").font(.system(.callout, design: .rounded).weight(.semibold)).foregroundStyle(.secondary)
                Spacer()
            } else {
                ForEach(entry.tasks.prefix(limit)) { row($0) }
                if entry.tasks.count > limit {
                    Text("+\(entry.tasks.count - limit) autres").font(.caption2.weight(.medium)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func row(_ t: WidgetTask) -> some View {
        HStack(spacing: 7) {
            Button(intent: CompleteTaskIntent(taskID: t.id, listID: t.listID)) {
                Circle().strokeBorder(t.priorityValue.color, lineWidth: 2).frame(width: family == .systemSmall ? 17 : 20, height: family == .systemSmall ? 17 : 20)
            }
            .buttonStyle(.plain)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 4) {
                    if let p = t.priorityValue {
                        Text(p.label).font(.system(size: 10, weight: .heavy, design: .rounded)).foregroundStyle(.white)
                            .padding(.horizontal, 4).background(p.color, in: Capsule())
                    }
                    Text(t.title).font(.system(size: family == .systemSmall ? 14 : 15, weight: .semibold, design: .rounded)).lineLimit(1)
                }
                if family != .systemSmall, let d = t.due {
                    Text(Theme.dueText(d)).font(.caption2).foregroundStyle(t.isOverdue ? .red : .secondary)
                }
            }
            Spacer(minLength: 0)
            if family != .systemSmall && t.favorite { Image(systemName: "star.fill").font(.caption).foregroundStyle(Theme.favorite) }
        }
    }

    // MARK: Écran verrouillé
    #if os(iOS)

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 1) {
            Label(title, systemImage: symbol).font(.caption.weight(.bold))
            if entry.tasks.isEmpty { Text("Rien d'urgent").font(.caption) }
            ForEach(entry.tasks.prefix(3)) { t in
                Text((t.priorityValue.map { $0.label + " " } ?? "") + t.title).font(.caption).lineLimit(1)
            }
        }
    }
    private var circular: some View {
        ZStack { AccessoryWidgetBackground(); VStack(spacing: 0) { Image(systemName: symbol).font(.caption); Text("\(entry.tasks.count)").font(.title3.weight(.bold)) } }
    }
    private var inline: some View {
        Label(entry.tasks.first.map { "\($0.title)" } ?? "Rien d'urgent", systemImage: symbol)
    }
    #endif
}

private extension WidgetConfiguration {
    func familiesFavorites() -> some WidgetConfiguration {
        #if os(iOS)
        supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryCircular, .accessoryInline])
        #else
        supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        #endif
    }
    func familiesPriorities() -> some WidgetConfiguration {
        #if os(iOS)
        supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular])
        #else
        supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        #endif
    }
}

// MARK: - Widgets

struct FavoritesWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PrioFavorites", provider: FavoritesProvider()) { entry in
            TaskWidgetView(entry: entry, title: "Favoris", symbol: "star.fill", tint: Theme.favorite, url: "prio://smart/favorites")
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Favoris")
        .description("Vos tâches favorites. Compatible avec le tableau de bord CarPlay.")
        .familiesFavorites()
    }
}

struct PrioritiesWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "PrioPriorities", intent: PriorityWidgetIntent.self, provider: PriorityProvider()) { entry in
            PrioritiesWidgetContent(entry: entry)
        }
        .configurationDisplayName("Priorités")
        .description("Vos tâches P1, P2 ou P3. Touchez le rond pour terminer.")
        .familiesPriorities()
    }
}

private struct PrioritiesWidgetContent: View {
    let entry: PrioEntry
    var body: some View {
        TaskWidgetView(entry: entry, title: entry.level.title, symbol: "flag.fill", tint: entry.level.tint,
                       url: "prio://smart/" + (entry.level == .all ? "all" : entry.level.rawValue))
            .containerBackground(.fill.tertiary, for: .widget)
    }
}

@main
struct PrioWidgetBundle: WidgetBundle {
    var body: some Widget {
        FavoritesWidget()
        PrioritiesWidget()
    }
}
