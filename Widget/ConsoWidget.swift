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
        .used: "Consommé",
        .remaining: "Restant"
    ]
}

extension WidgetCounter: AppEnum {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Compteur"
    static let caseDisplayRepresentations: [WidgetCounter: DisplayRepresentation] = [
        .internet: "Internet", .sms: "SMS", .calls: "Appels", .all: "Tous les compteurs"
    ]
}

extension UsageZone: AppEnum {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Zone"
    static let caseDisplayRepresentations: [UsageZone: DisplayRepresentation] = [
        .app: "Zone de l’app", .france: "France", .europeDOM: "UE et DOM"
    ]
}

struct ConsoConfiguration: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "YouPrice Conso"
    static let description = IntentDescription("Suivez un compteur ou les trois consommations de la ligne sur un seul widget.")

    @Parameter(title: "Ligne", description: "Par défaut, ce widget suit la ligne choisie dans l’app.")
    var line: WidgetLine?

    @Parameter(title: "Zone", description: "L’UE et les DOM partagent une même enveloppe Internet.", default: .app)
    var zone: UsageZone

    @Parameter(title: "Compteur", description: "Le mode « Tous les compteurs » réunit les consommations et leurs plafonds.", default: .internet)
    var counter: WidgetCounter

    @Parameter(title: "Jauge", description: "Si le forfait est illimité ou le plafond inconnu, la consommation reste affichée.", default: .used)
    var gaugeMode: GaugeMode

    @Parameter(title: "Forfait (Go)",
               description: "Facultatif. Indiquez le volume inclus en France si YouPrice ne le précise pas.",
               controlStyle: .field)
    var allowance: Double?

    static var parameterSummary: some ParameterSummary {
        Switch(\.$counter) {
            Case(.internet) {
                When(\.$zone, .equalTo, UsageZone.europeDOM) {
                    Summary {
                        \.$line
                        \.$zone
                        \.$counter
                        \.$gaugeMode
                    }
                } otherwise: {
                    Summary {
                        \.$line
                        \.$zone
                        \.$counter
                        \.$gaugeMode
                        \.$allowance
                    }
                }
            }
            Case(.all) {
                When(\.$zone, .equalTo, UsageZone.europeDOM) {
                    Summary {
                        \.$line
                        \.$zone
                        \.$counter
                    }
                } otherwise: {
                    Summary {
                        \.$line
                        \.$zone
                        \.$counter
                        \.$allowance
                    }
                }
            }
            DefaultCase {
                Summary {
                    \.$line
                    \.$zone
                    \.$counter
                    \.$gaugeMode
                }
            }
        }
    }

    var lineID: String? { line?.id == WidgetLine.appLine.id ? nil : line?.id }

    var fallbackLimitGB: Double? {
        guard zone != .europeDOM, counter.includesInternet, let allowance, allowance.isFinite, allowance > 0 else { return nil }
        return allowance
    }
}

private struct ConsoEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
    let gaugeMode: GaugeMode
    let counter: WidgetCounter
    let zone: UsageZone
}

private struct ConsoProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> ConsoEntry {
        ConsoEntry(date: .now, snapshot: .example, gaugeMode: .used, counter: .internet, zone: .app)
    }

    func snapshot(for configuration: ConsoConfiguration, in context: Context) async -> ConsoEntry {
        let snapshot = context.isPreview ? WidgetSnapshot.example(for: configuration.zone)
            : UsageStore.cached(lineID: configuration.lineID, fallbackLimitGB: configuration.fallbackLimitGB,
                                zone: configuration.zone)
        return ConsoEntry(date: .now, snapshot: snapshot.forCounter(configuration.counter),
                          gaugeMode: configuration.gaugeMode, counter: configuration.counter, zone: configuration.zone)
    }

    func timeline(for configuration: ConsoConfiguration, in context: Context) async -> Timeline<ConsoEntry> {
        var snapshot = await UsageStore.refreshWidget(lineID: configuration.lineID, fallbackLimitGB: configuration.fallbackLimitGB,
                                                      zone: configuration.zone)
            .forCounter(configuration.counter)
        let now = Date()
        if let expires = snapshot.expiresAt, expires <= now { snapshot.issue = .expired }
        func entry(_ date: Date, _ value: WidgetSnapshot) -> ConsoEntry {
            ConsoEntry(date: date, snapshot: value, gaugeMode: configuration.gaugeMode,
                       counter: configuration.counter, zone: configuration.zone)
        }
        var entries = [entry(now, snapshot)]
        // Programmer les changements locaux même si iOS diffère le prochain accès réseau.
        if snapshot.issue == nil, let stale = snapshot.staleAt, stale > now,
           stale < (snapshot.expiresAt ?? .distantFuture) {
            entries.append(entry(stale, snapshot))
        }
        if let expires = snapshot.expiresAt, expires > now, snapshot.issue != .expired {
            var expired = snapshot
            expired.issue = .expired
            entries.append(entry(expires, expired))
        }
        let policy: TimelineReloadPolicy
        switch snapshot.issue {
        case .selectMeter where configuration.counter == .all:
            // Laisser les SMS et appels s’actualiser tant que la zone reste à choisir.
            policy = .after(now.addingTimeInterval(30 * 60))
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
        Group {
            switch family {
            case .accessoryCircular, .accessoryRectangular:
                LockScreenCard(snapshot: entry.snapshot, date: entry.date, circular: family == .accessoryCircular,
                               gaugeMode: entry.gaugeMode, counter: entry.counter)
                    .containerBackground(for: .widget) { Color.clear }
            default:
                ConsoCard(snapshot: entry.snapshot, date: entry.date, compact: family == .systemSmall,
                          gaugeMode: entry.gaugeMode, counter: entry.counter)
                    .containerBackground(for: .widget) { ConsoCard.background }
            }
        }
        .widgetURL(entry.snapshot.actionURL(for: entry.counter, zone: entry.zone))
    }
}

@main
struct ConsoWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "ConsoWidget", intent: ConsoConfiguration.self, provider: ConsoProvider()) { entry in
            WidgetContent(entry: entry)
        }
        .configurationDisplayName("YouPrice Conso")
        .description("Suivez Internet, vos SMS et vos appels, séparément ou ensemble.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
        .contentMarginsDisabled()
    }
}
