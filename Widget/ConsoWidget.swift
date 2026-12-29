import AppIntents
import SwiftUI
import WidgetKit

struct WidgetLine: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Ligne"
    static let defaultQuery = WidgetLineQuery()
    static let appLine = WidgetLine(id: "app", label: "Ligne de l’app")

    let id: String
    let label: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(label)")
    }
}

struct WidgetLineQuery: EntityQuery {
    func defaultResult() async -> WidgetLine? { .appLine }

    func suggestedEntities() async throws -> [WidgetLine] {
        [.appLine] + UsageStore.live.lineChoices().map {
            WidgetLine(id: $0.id, label: $0.label)
        }
    }

    func entities(for identifiers: [String]) async throws -> [WidgetLine] {
        let available = try await suggestedEntities()
        // Conserver l’identité de chaque ligne, y compris si le trousseau est verrouillé.
        // Renvoyer nil risquerait de faire suivre à ce widget la ligne de l’app.
        return identifiers.map { id in
            available.first { $0.id == id } ?? WidgetLine(id: id, label: "Ligne indisponible")
        }
    }
}

extension GaugeMode: AppEnum {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Jauge"
    static let caseDisplayRepresentations: [GaugeMode: DisplayRepresentation] = [
        .used: "Volume consommé",
        .remaining: "Volume restant"
    ]
}

struct ConsoConfiguration: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Ma conso YouPrice"
    static let description = IntentDescription("Choisissez la ligne et le volume à suivre. Le forfait en Go est facultatif.")

    @Parameter(title: "Ligne", description: "Par défaut, ce widget suit la ligne choisie dans Ma conso.")
    var line: WidgetLine?

    @Parameter(title: "Jauge", description: "Volume affiché dans l’anneau ou au-dessus de la barre.", default: .used)
    var gaugeMode: GaugeMode

    @Parameter(title: "Forfait (Go)",
               description: "Facultatif. Indiquez le volume inclus si YouPrice ne le précise pas.",
               controlStyle: .field)
    var allowance: Double?

    static var parameterSummary: some ParameterSummary {
        Summary {
            \.$line
            \.$gaugeMode
            \.$allowance
        }
    }

    var lineID: String? { line?.id == WidgetLine.appLine.id ? nil : line?.id }

    var fallbackLimitGB: Double? {
        guard let allowance, allowance.isFinite, allowance > 0 else { return nil }
        return allowance
    }
}

private struct ConsoEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
    let gaugeMode: GaugeMode
}

private struct ConsoProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> ConsoEntry {
        ConsoEntry(date: .now, snapshot: .example, gaugeMode: .used)
    }

    func snapshot(for configuration: ConsoConfiguration, in context: Context) async -> ConsoEntry {
        let snapshot = context.isPreview ? WidgetSnapshot.example
            : UsageStore.cached(lineID: configuration.lineID, fallbackLimitGB: configuration.fallbackLimitGB)
        return ConsoEntry(date: .now, snapshot: snapshot, gaugeMode: configuration.gaugeMode)
    }

    func timeline(for configuration: ConsoConfiguration, in context: Context) async -> Timeline<ConsoEntry> {
        var snapshot = await UsageStore.refreshWidget(lineID: configuration.lineID, fallbackLimitGB: configuration.fallbackLimitGB)
        let now = Date()
        if let expires = snapshot.expiresAt, expires <= now { snapshot.issue = .expired }
        let mode = configuration.gaugeMode
        var entries = [ConsoEntry(date: now, snapshot: snapshot, gaugeMode: mode)]
        // Programmer les changements locaux même si iOS diffère le prochain accès réseau.
        if snapshot.issue == nil, let stale = snapshot.staleAt, stale > now,
           stale < (snapshot.expiresAt ?? .distantFuture) {
            entries.append(ConsoEntry(date: stale, snapshot: snapshot, gaugeMode: mode))
        }
        if let expires = snapshot.expiresAt, expires > now, snapshot.issue != .expired {
            var expired = snapshot
            expired.issue = .expired
            entries.append(ConsoEntry(date: expires, snapshot: expired, gaugeMode: mode))
        }
        let policy: TimelineReloadPolicy
        switch snapshot.issue {
        case .signedOut, .expired, .selectLine, .selectMeter, .lineUnavailable, .noLines, .storage:
            // L’app demandera un rechargement après intervention de l’utilisateur.
            policy = .never
        default:
            policy = .after(now.addingTimeInterval(30 * 60))
        }
        return Timeline(entries: entries, policy: policy)
    }
}

private struct WidgetContent: View {
    let entry: ConsoEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        ConsoCard(snapshot: entry.snapshot, date: entry.date, compact: family == .systemSmall,
                  gaugeMode: entry.gaugeMode)
            .containerBackground(for: .widget) { ConsoCard.background }
            .widgetURL(entry.snapshot.actionURL)
    }
}

@main
struct ConsoWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "ConsoWidget", intent: ConsoConfiguration.self, provider: ConsoProvider()) { entry in
            WidgetContent(entry: entry)
        }
        .configurationDisplayName("Ma conso YouPrice")
        .description("Choisissez une ligne et affichez le volume consommé ou restant dans la jauge.")
        .supportedFamilies([.systemSmall, .systemMedium])
        .contentMarginsDisabled()
    }
}
