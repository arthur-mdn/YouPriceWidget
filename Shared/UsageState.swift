import Foundation

enum PortalError: String, Codable, Error, Sendable {
    case signedOut, expired, offline, unavailable, rateLimited, invalidResponse
    case noLines, lineUnavailable, selectLine, selectMeter, locked, storage

    var shortTitle: String {
        switch self {
        case .signedOut: "Connexion requise"
        case .expired: "Session expirée"
        case .offline: "Hors connexion"
        case .unavailable: "Service indisponible"
        case .rateLimited: "Trop de requêtes"
        case .invalidResponse: "Relevé illisible"
        case .noLines: "Aucune ligne active"
        case .lineUnavailable: "Ligne indisponible"
        case .selectLine: "Ligne à choisir"
        case .selectMeter: "Compteur Internet à choisir"
        case .locked: "iPhone verrouillé"
        case .storage: "Session inaccessible"
        }
    }

    var actionLabel: String {
        switch self {
        case .signedOut: "Se connecter"
        case .expired: "Se reconnecter"
        case .selectLine: "Choisir la ligne"
        case .lineUnavailable: "Modifier le widget"
        case .selectMeter: "Choisir le compteur Internet"
        case .locked: "Déverrouiller"
        default: "Réessayer"
        }
    }

    var explanation: String {
        switch self {
        case .signedOut: "Connectez-vous à votre espace client YouPrice."
        case .expired: "YouPrice demande une nouvelle connexion pour actualiser les chiffres."
        case .offline: "Vérifiez votre accès à Internet, puis relancez le relevé."
        case .unavailable: "Le portail ne répond pas pour le moment. Réessayez un peu plus tard."
        case .rateLimited: "YouPrice limite les demandes. Patientez avant de réessayer."
        case .invalidResponse: "Aucun compteur reconnu dans le relevé. Le suivi peut être en attente ou son format avoir changé."
        case .noLines: "YouPrice ne signale aucune ligne active. Réessayez après l’activation de votre SIM."
        case .lineUnavailable: "Cette ligne n’est plus disponible. Maintenez le doigt sur le widget, puis choisissez « Modifier le widget » pour sélectionner une autre ligne."
        case .selectLine: "Choisissez la ligne à suivre par défaut."
        case .selectMeter: "Choisissez le compteur Internet à suivre pour cette ligne."
        case .locked: "Déverrouillez votre iPhone après le redémarrage pour accéder au relevé."
        case .storage: "L’app n’a pas pu lire ou enregistrer votre session sur cet iPhone. Réessayez dans un instant."
        }
    }

    var needsLogin: Bool { self == .signedOut || self == .expired }
}

enum UsageZone: String, Codable, CaseIterable, Sendable {
    case app, france, europeDOM
}

struct WidgetSnapshot: Codable, Equatable, Sendable {
    var lineLabel: String?
    var meter: UsageMeter?
    var updatedAt: Date?
    var issue: PortalError?
    var expiresAt: Date?
    var lineID: String?
    var sms: CommunicationMeter?
    var calls: CommunicationMeter?
    // Non-nil only when this snapshot is scoped to the shared EU/DOM allowance.
    var roaming: RoamingUsage?

    var isDemo: Bool { lineLabel.map(UsageState.demoLines.contains) ?? false }

    var hasReadings: Bool { meter != nil || sms != nil || calls != nil || (roaming != nil && updatedAt != nil) }

    static let signedOut = WidgetSnapshot(issue: .signedOut)
    static var example: Self {
        Self(lineLabel: "•• •• •• 12 34",
             meter: UsageMeter(id: "example", title: "Internet en France", usedGB: 32.4, limitGB: 100),
             updatedAt: .now,
             sms: CommunicationMeter(used: 124, quota: .unlimited),
             calls: CommunicationMeter(used: 83 * 60, quota: .limited(2 * 3600)))
    }

    static func example(for zone: UsageZone) -> Self {
        guard zone == .europeDOM else { return .example }
        return Self(lineLabel: "•• •• •• 12 34",
                    meter: UsageMeter(id: "example-ue", title: "UE et DOM", usedGB: 2.4, limitGB: 18),
                    updatedAt: .now, sms: .init(used: 15, quota: .unlimited),
                    calls: .init(used: 480, quota: .unlimited), roaming: .init(limitGB: 18))
    }

    static var billingCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris") ?? .current
        return calendar
    }

    static func nextQuotaReset(after date: Date) -> Date? {
        billingCalendar.dateInterval(of: .month, for: date)?.end
    }

    var staleAt: Date? {
        guard let updatedAt else { return nil }
        let ageLimit = updatedAt.addingTimeInterval(6 * 3600)
        return min(ageLimit, Self.nextQuotaReset(after: updatedAt) ?? ageLimit)
    }

    func isStale(at date: Date) -> Bool {
        guard let staleAt else { return true }
        return date >= staleAt
    }

    var actionURL: URL {
        let base = issue?.needsLogin == true ? "maconso-yp://login" : "maconso-yp://refresh"
        guard let lineID, let uuid = UUID(uuidString: lineID) else { return URL(string: base)! }
        return URL(string: base + "?line=" + uuid.uuidString)!
    }

    func actionURL(for counter: WidgetCounter, zone: UsageZone = .app) -> URL {
        var url = actionURL
        if counter != .internet { url.append(queryItems: [URLQueryItem(name: "counter", value: counter.rawValue)]) }
        if zone != .app { url.append(queryItems: [URLQueryItem(name: "zone", value: zone.rawValue)]) }
        return url
    }
}

// WidgetKit receives a random identifier and a masked label, never the number itself.
struct LineChoice: Identifiable, Sendable {
    let id: String
    let label: String
}

struct LineRecord: Codable, Sendable {
    var id = UUID().uuidString
    var meters: [UsageMeter] = []
    var meterID: String?
    var updatedAt: Date?
    var attemptedAt: Date?
    var issue: PortalError?
    var sms: CommunicationMeter?
    var calls: CommunicationMeter?
    var roaming: RoamingUsage?
    var preferredZone: UsageZone?

    var selectedMeter: UsageMeter? { meters.first { $0.id == meterID } }

    mutating func receive(_ report: UsageReport, at date: Date, preferDomestic: Bool) {
        let firstReading = meters.isEmpty && meterID == nil
        if preferredZone == nil && selectedMeter?.isRoaming == true { preferredZone = .europeDOM }
        meters = report.meters
        sms = report.sms
        calls = report.calls
        roaming = report.roaming
        updatedAt = date
        // Keep the preferred Internet zone if this report only contains SMS or calls.
        if firstReading && preferredZone == nil && meters.isEmpty && sms == nil && calls == nil &&
            (roaming?.sms != nil || roaming?.calls != nil) {
            preferredZone = .europeDOM
        } else if firstReading && preferDomestic && meters.count > 1 {
            // A newly pinned line can start on its unique domestic data meter.
            let domestic = meters.filter { $0.shortTitle == "Internet en France" }
            if domestic.count == 1 { meterID = domestic[0].id }
        } else if !meters.isEmpty && selectedMeter == nil {
            meterID = firstReading && meters.count == 1 ? meters[0].id : nil
        }
        issue = !meters.isEmpty && meterID == nil ? .selectMeter : nil
    }
}

struct UsageState: Codable, Sendable {
    var revision = UUID()
    var session: PortalSession?
    var demoStep: Int?
    var isDemo: Bool { demoStep != nil && session == nil }
    var canBrowse: Bool { session != nil || isDemo }
    var lines: [String]
    var appLine: String?
    var records: [String: LineRecord] = [:]
    var accountIssue: PortalError?
    var discoveryAttempt: Date?
    var rateLimitedAt: Date?
    var pendingAppKey: String?

    // A widget can temporarily show a different line in the app. Neither this context
    // nor migration bookkeeping is serialized back to the shared keychain.
    var displayedID: String?
    var needsMigration = false

    enum CodingKeys: String, CodingKey {
        case revision, session, demoStep, lines, appLine, records, accountIssue, discoveryAttempt, rateLimitedAt, pendingAppKey
    }

    private enum LegacyKeys: String, CodingKey {
        case line, meters, meterID, updatedAt, attemptedAt, issue
    }

    init(session: PortalSession? = nil, lines: [String] = [], line: String? = nil,
         meters: [UsageMeter] = [], meterID: String? = nil, updatedAt: Date? = nil,
         attemptedAt: Date? = nil, issue: PortalError? = nil) {
        self.session = session
        self.lines = lines
        appLine = line
        for number in lines { records[Self.key(number)] = LineRecord() }
        if let line {
            records[Self.key(line)] = LineRecord(meters: meters, meterID: meterID,
                                                 updatedAt: updatedAt, attemptedAt: attemptedAt)
        }
        if issue == .rateLimited { rateLimitedAt = attemptedAt }
        if let line, let issue, !issue.needsLogin {
            records[Self.key(line)]?.issue = issue
        } else {
            accountIssue = issue
            discoveryAttempt = attemptedAt
        }
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let session = try c.decodeIfPresent(PortalSession.self, forKey: .session)
        let lines = try c.decode([String].self, forKey: .lines)
        if c.contains(.records) {
            self.init(session: session, lines: lines)
            demoStep = try c.decodeIfPresent(Int.self, forKey: .demoStep)
            appLine = try c.decodeIfPresent(String.self, forKey: .appLine)
            records = try c.decode([String: LineRecord].self, forKey: .records)
            accountIssue = try c.decodeIfPresent(PortalError.self, forKey: .accountIssue)
            discoveryAttempt = try c.decodeIfPresent(Date.self, forKey: .discoveryAttempt)
            rateLimitedAt = try c.decodeIfPresent(Date.self, forKey: .rateLimitedAt)
            pendingAppKey = try c.decodeIfPresent(String.self, forKey: .pendingAppKey)
        } else {
            let old = try decoder.container(keyedBy: LegacyKeys.self)
            try self.init(session: session, lines: lines,
                          line: old.decodeIfPresent(String.self, forKey: .line),
                          meters: old.decodeIfPresent([UsageMeter].self, forKey: .meters) ?? [],
                          meterID: old.decodeIfPresent(String.self, forKey: .meterID),
                          updatedAt: old.decodeIfPresent(Date.self, forKey: .updatedAt),
                          attemptedAt: old.decodeIfPresent(Date.self, forKey: .attemptedAt),
                          issue: old.decodeIfPresent(PortalError.self, forKey: .issue))
            needsMigration = true
            // Re-read old counters without an allowance on the first update after migration.
            if let line, let selectedMeter, selectedMeter.limitGB == nil && issue == nil {
                records[Self.key(line)]?.attemptedAt = nil
            }
        }
        revision = try c.decode(UUID.self, forKey: .revision)
    }

    // All supported French formats have the same last nine digits.
    static func key(_ number: String) -> String { String(number.suffix(9)) }

    func viewing(_ id: String?) -> Self {
        var copy = self
        copy.displayedID = id
        return copy
    }

    var line: String? {
        guard let displayedID else { return appLine }
        return lines.first { records[Self.key($0)]?.id == displayedID }
    }

    var record: LineRecord? { line.flatMap { records[Self.key($0)] } }
    var meters: [UsageMeter] { record?.meters ?? [] }
    var updatedAt: Date? { record?.updatedAt }
    var attemptedAt: Date? { record?.attemptedAt ?? (line == nil ? discoveryAttempt : nil) }
    var meterID: String? { record?.meterID }
    var selectedMeter: UsageMeter? { record?.selectedMeter }

    var issue: PortalError? {
        if let accountIssue, accountIssue != .selectLine { return accountIssue }
        if displayedID != nil && line == nil { return .lineUnavailable }
        return line == nil ? accountIssue : record?.issue
    }

    func reconnecting(_ newSession: PortalSession) -> Self {
        if isDemo { return Self(session: newSession) }
        // Keep only preferences, hidden until the portal revalidates the numbers.
        // A temporary network error during sign-in must not orphan existing widgets.
        var fresh = Self(session: newSession)
        fresh.pendingAppKey = appLine.map(Self.key) ?? pendingAppKey
        fresh.records = records.mapValues { LineRecord(id: $0.id, meterID: $0.meterID, preferredZone: $0.preferredZone) }
        return fresh
    }

    mutating func applyLines(_ active: [String]) {
        let prior = appLine.map(Self.key) ?? pendingAppKey
        pendingAppKey = nil
        var next = [String: LineRecord]()
        for number in active {
            let key = Self.key(number)
            next[key] = records[key] ?? LineRecord()
        }
        records = next
        lines = active
        appLine = active.first { Self.key($0) == prior }
        if appLine == nil && active.count == 1 && prior == nil { appLine = active.first }
        accountIssue = active.isEmpty ? .noLines : (appLine == nil ? .selectLine : nil)
    }

    mutating func expire() {
        session = nil
        accountIssue = .expired
    }

    // Pour le sélecteur uniquement. Le widget reçoit toujours un libellé masqué.
    static func formattedLine(_ number: String) -> String {
        guard number.count >= 10 else { return number }
        let prefix = number.dropLast(9)
        let first = number.dropLast(8).suffix(1)
        let start = prefix == "0" ? "0\(first)" : "\(prefix) \(first)"
        return ([start] + digitPairs(String(number.suffix(8)))).joined(separator: " ")
    }

    private static func digitPairs(_ digits: String) -> [String] {
        stride(from: 0, to: digits.count, by: 2).map {
            String(digits.dropFirst($0).prefix(2))
        }
    }

    // En cas de suffixe identique sur six chiffres, garder le même repère dans l’app et le widget.
    func lineAlias(for number: String) -> String? {
        guard lines.contains(where: { $0 != number && $0.suffix(6) == number.suffix(6) }),
              let index = lines.firstIndex(of: number) else { return nil }
        return "Ligne \(index + 1)"
    }

    func label(for number: String) -> String {
        if isDemo { return number }
        if let alias = lineAlias(for: number) { return alias }
        let collision = lines.contains { $0 != number && $0.suffix(4) == number.suffix(4) }
        let pairs = Self.digitPairs(String(number.suffix(collision ? 6 : 4)))
        // Keep the five pairs of a French mobile number, including for +33 numbers.
        let masked = Array(repeating: "••", count: 5 - pairs.count)
        return (masked + pairs).joined(separator: " ")
    }

    var snapshot: WidgetSnapshot { widgetSnapshot(fallbackLimitGB: nil) }

    func widgetSnapshot(fallbackLimitGB: Double?, zone: UsageZone = .app) -> WidgetSnapshot {
        let preference = zone == .app ? record?.preferredZone ?? .app : zone
        let isRoaming = preference == .europeDOM || (preference == .app && selectedMeter?.isRoaming == true)
        let regional = isRoaming ? record?.roaming ?? RoamingUsage() : nil
        var meter = selectedMeter
        var notice = issue
        if preference != .app {
            let candidates = meters.filter { isRoaming ? $0.isRoaming : $0.isDomestic }
            if !candidates.contains(where: { $0.id == meterID }) {
                let combined = candidates.filter(\.isCombinedRoaming)
                meter = combined.count == 1 ? combined.first : (candidates.count == 1 ? candidates.first : nil)
            }
            if notice == .selectMeter, meter != nil || candidates.isEmpty { notice = nil }
            if notice == nil, meter == nil && candidates.count > 1 { notice = .selectMeter }
        }
        var result = WidgetSnapshot(lineLabel: line.map(label), meter: meter, updatedAt: updatedAt,
                                    issue: notice, expiresAt: session?.expiresAt, lineID: displayedID,
                                    sms: isRoaming ? regional?.sms : record?.sms,
                                    calls: isRoaming ? regional?.calls : record?.calls, roaming: regional)
        if !isRoaming, let meter = result.meter, meter.limitGB == nil,
           let limit = fallbackLimitGB, limit.isFinite, limit > 0 {
            result.meter = UsageMeter(id: meter.id, title: meter.title, usedGB: meter.usedGB, limitGB: limit)
        }
        return result
    }
}

// Non-numeric line names cannot collide with real subscriber numbers.
// Each demo gets fresh record IDs, just like a newly connected account.
extension UsageState {
    static let demoLines = ["Démo 1", "Démo 2"]

    static func demo(at date: Date) -> Self {
        var state = Self(lines: demoLines, line: demoLines.first)
        state.simulate(step: 0, at: date)
        return state
    }

    mutating func simulate(step: Int, at date: Date) {
        demoStep = step
        for (index, line) in Self.demoLines.enumerated() {
            let first = index == 0
            let roamingLimit = first ? 18.0 : 5.0
            let report = UsageReport(
                meters: [
                    UsageMeter(id: "fr", title: "France",
                               usedGB: (first ? 32.4 : 0.675) + Double(step) * 0.3,
                               limitGB: first ? 100 : 20),
                    UsageMeter(id: "ue", title: "UE et DOM",
                               usedGB: (first ? 2.4 : 0.125) + Double(step) * 0.1,
                               limitGB: roamingLimit)
                ],
                sms: .init(used: (first ? 124 : 37) + 2 * step, quota: first ? .unlimited : .limited(200)),
                calls: .init(used: ((first ? 83 : 26) + step) * 60, quota: first ? .limited(7200) : .unlimited),
                roaming: .init(limitGB: roamingLimit,
                               sms: .init(used: (first ? 15 : 4) + step, quota: .unlimited),
                               calls: .init(used: ((first ? 8 : 3) + step) * 60, quota: .limited(3600))))
            let key = Self.key(line)
            records[key]?.receive(report, at: date, preferDomestic: true)
            records[key]?.attemptedAt = date
        }
    }
}
