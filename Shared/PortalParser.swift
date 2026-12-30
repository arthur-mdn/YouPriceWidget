import Foundation

struct UsageReport: Equatable, Sendable {
    var meters: [UsageMeter]
    var sms: CommunicationMeter?
    var calls: CommunicationMeter?

    var isEmpty: Bool { meters.isEmpty && sms == nil && calls == nil }
}

// Counts for SMS, whole seconds for calls. Missing limits do not imply unlimited use.
struct CommunicationMeter: Codable, Equatable, Sendable {
    let used: Int
    let quota: Quota

    enum Quota: Codable, Equatable, Sendable {
        case limited(Int), unlimited, unknown
    }
}

struct UsageMeter: Codable, Equatable, Sendable, Identifiable {
    let id: String
    let title: String
    let usedGB: Double
    let limitGB: Double?

    var shortTitle: String {
        areaTitle.map { "Internet " + $0 } ?? title
    }

    var selectorTitle: String {
        guard let areaTitle else { return title }
        return areaTitle.prefix(1).uppercased() + areaTitle.dropFirst()
    }

    // Keep the portal label and identifier unchanged, including in existing snapshots.
    private var areaTitle: String? {
        let label = PortalParser.normalized(title)
        guard !label.contains(#/\b(?:hors|bonus|recharge|option|pass|supplementaire)\b/#) else { return nil }
        let compact: String
        switch Coverage(label) {
        case .france: compact = "en France"
        case .europe: compact = "en Europe"
        case .europeDOM: compact = "Europe et DOM"
        case .dom: compact = "DOM"
        default: return nil
        }
        let suffix = title.firstMatch(of: #/ \([0-9]+\)$/#)?.output ?? ""
        return compact + suffix
    }
}

private enum Coverage {
    case france, europe, dom, europeDOM, unknown, mixed

    init(_ normalized: String) {
        let france = normalized.contains(#/\b(?:france|metropole|metropolitaine)\b/#)
        let europe = normalized.contains(#/\b(?:europe|ue|eu|union europeenne)\b/#)
        let dom = normalized.contains(#/\bdom\b/#)
        if (france && (europe || dom)) || normalized.contains(#/\b(?:international|etranger|monde|tom|roaming)\b/#) {
            self = .mixed
        } else if france {
            self = .france
        } else if europe {
            self = dom ? .europeDOM : .europe
        } else {
            self = dom ? .dom : .unknown
        }
    }
}

enum PortalParser {
    static func lines(from data: Data) throws -> [String] {
        guard let numbers = try? JSONDecoder().decode([String].self, from: data) else {
            throw PortalError.invalidResponse
        }
        var seen = Set<String>()
        var lines: [String] = []
        for value in numbers {
            let number = value.filter { !$0.isWhitespace }
            guard number.wholeMatch(of: #/(?:0|(?:\+|00)?33)[67][0-9]{8}/#) != nil else {
                throw PortalError.invalidResponse
            }
            if seen.insert(String(number.suffix(9))).inserted {
                lines.append(number)
            }
        }
        return lines
    }

    static func meters(from data: Data) throws -> [UsageMeter] {
        try report(from: data).meters
    }

    // “Mon forfait” displays the comma-separated clauses of Product.inFrance.
    // Read complete benefits only, never per-call restrictions or destination counts.
    static func applyDomesticAllowances(_ text: String, to report: inout UsageReport) {
        var sms: [CommunicationMeter.Quota] = []
        var calls: [CommunicationMeter.Quota] = []
        let clauses = text.replacing(#/[0-9],[0-9]/#) { $0.output.replacing(",", with: ".") }
        for clause in clauses.split(separator: ",") {
            let benefit = normalized(String(clause))
                .replacing(#/\.$/#, with: "")
                .replacing(#/ (?:vers la|en) france(?: metropolitaine)?$/#, with: "")
            if benefit.wholeMatch(of: #/appels? et sms(?: *\/ *mms)? illimites/#) != nil {
                sms.append(.unlimited)
                calls.append(.unlimited)
            } else if benefit.wholeMatch(of: #/sms(?: *\/ *mms)? illimites?/#) != nil {
                sms.append(.unlimited)
            } else if benefit.wholeMatch(of: #/appels? illimites?/#) != nil {
                calls.append(.unlimited)
            } else if benefit.first?.isNumber == true && benefit.hasSuffix(" sms") {
                sms.append(Service.sms.quota(benefit, context: ""))
            } else if benefit.first?.isNumber == true && benefit.contains(#/ d['’]appels?$/#) {
                calls.append(Service.calls.quota(benefit, context: ""))
            }
        }
        func completing(_ meter: CommunicationMeter?, from limits: [CommunicationMeter.Quota]) -> CommunicationMeter? {
            guard let meter, meter.quota == .unknown, let limit = limits.first,
                  limits.allSatisfy({ $0 == limit }) else { return meter }
            return CommunicationMeter(used: meter.used, quota: limit)
        }
        report.sms = completing(report.sms, from: sms)
        report.calls = completing(report.calls, from: calls)
    }

    static func report(from data: Data) throws -> UsageReport {
        guard let report = try? JSONDecoder().decode(Report.self, from: data) else {
            throw PortalError.invalidResponse
        }
        var meters: [UsageMeter] = []
        var communications: [Service: [(domestic: Bool, meter: CommunicationMeter)]] = [:]
        var occurrences: [String: Int] = [:]
        for category in report.categories {
            for section in category.sousCategories {
                for detail in section.detais {
                    let labels = [category.libelle, section.libelle, detail.libelle].compactMap { $0 }
                    let headings = labels.map(normalized)
                    let context = headings.joined(separator: " · ")
                    guard !context.contains(#/\b(?:restante?s?|disponibles?|solde)\b/#) else { continue }
                    if let service = Service(labels: headings, detail: detail) {
                        let area = Coverage(context)
                        guard area == .france || area == .unknown,
                              let reading = service.reading(detail, context: context) else { continue }
                        let domestic = area == .france || context.contains(#/\b(?:nationales?|nationals?|nationaux)\b/#)
                        communications[service, default: []].append((domestic, reading))
                        continue
                    }
                    guard let reading = detail.valeur.reading else { continue }
                    let reference = detail.valeurRef?.reference
                    let unit = unitInLabels(labels)
                    guard let factor = reading.used.factor ?? unit ?? reference?.factor ?? reading.limit?.factor
                    else { continue }
                    let volume = reading.used.value * factor
                    guard volume.isFinite, volume >= 0 else { continue }
                    let quota: Double?
                    if detail.valeurRef?.isEmpty == false {
                        let explicit = reference?.gigabytes(defaultingTo: unit ?? factor)
                        let embedded = reading.limit?.gigabytes(defaultingTo: unit)
                        quota = embedded == nil || embedded == explicit ? explicit : nil
                    } else if let limit = reading.limit {
                        quota = limit.gigabytes(defaultingTo: unit)
                    } else {
                        quota = labeledLimit(for: detail, in: section, category: category, labels: labels)
                    }

                    let title = title(for: labels)
                    let key = normalized(title).split { !$0.isLetter && !$0.isNumber }.joined(separator: "-")
                    occurrences[key, default: 0] += 1
                    let index = occurrences[key, default: 1]
                    meters.append(UsageMeter(
                        id: index == 1 ? key : "\(key)#\(index)",
                        title: index == 1 ? title : "\(title) (\(index))",
                        usedGB: volume,
                        limitGB: quota
                    ))
                }
            }
        }
        // Prefer a national total. Never sum overlapping or ambiguous subtotals.
        func selected(_ service: Service) -> CommunicationMeter? {
            guard let readings = communications[service] else { return nil }
            let domestic = readings.filter(\.domestic)
            let candidates = domestic.isEmpty ? readings : domestic
            return candidates.count == 1 ? candidates[0].meter : nil
        }
        return UsageReport(meters: meters.sorted { priority($0) < priority($1) },
                           sms: selected(.sms), calls: selected(.calls))
    }

    // The portal displays each "valeur / valeurRef" as used / allowance.
    // No unit is inferred from a number or a generic “Internet” heading alone.
    private struct Report: Decodable {
        let categories: [Category]

        struct Category: Decodable {
            let libelle: String?
            let sousCategories: [Section]
        }

        struct Section: Decodable {
            let libelle: String?
            let detais: [Detail] // Spelling used by the YouPrice portal.
        }

        struct Detail: Decodable {
            let libelle: String?
            let valeur: Field
            let valeurRef: Field?
        }
    }

    private struct Field: Decodable {
        private var number: Double?
        private var text = ""

        var isEmpty: Bool { number == nil && text.isEmpty }

        var amount: String {
            guard let number else { return text }
            return Int(exactly: number).map(String.init) ?? ""
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if container.decodeNil() { return }
            number = try? container.decode(Double.self)
            if number == nil { text = normalized(try container.decode(String.self)) }
        }

        var reading: (used: Quantity, limit: Quantity?)? {
            if let number { return (Quantity(value: number, factor: nil), nil) }
            if let amount = Quantity.parse(text) { return (amount, nil) }
            guard let pair = text.wholeMatch(of: #/(.+?) *(?:\/| sur ) *(.+)/#),
                  let used = Quantity.parse(String(pair.1)),
                  let limit = Quantity.limit(String(pair.2))
            else { return nil }
            return (used, limit)
        }

        var reference: Quantity? {
            if let number { return Quantity(value: number, factor: nil) }
            return Quantity.limit(text)
        }
    }

    private enum Service {
        case sms, calls

        init?(labels: [String], detail: Report.Detail) {
            // A detail labelled "SMS" may be a child of a shared "SMS / MMS" heading.
            for text in labels.reversed() {
                guard !text.contains(#/\b(?:mms|internet|data)\b/#) else { return nil }
                let sms = text.contains(#/\b(?:sms|textos?)\b/#)
                let calls = text.contains(#/\b(?:appels?|voix|vocal|vocales?|vocaux)\b/#)
                if sms && calls { return nil }
                if sms || calls {
                    self = sms ? .sms : .calls
                    return
                }
            }
            let unit = #/^(?:[0-9][0-9 ]*)?sms\b/#
            guard detail.valeur.amount.contains(unit) || detail.valeurRef?.amount.contains(unit) == true else { return nil }
            self = .sms
        }

        func reading(_ detail: Report.Detail, context: String) -> CommunicationMeter? {
            let excluded = #/\b(?:hors|surtaxes?|speciaux|recus?|entrants?|internationaux|internationales?|itinerance|correspondants?|destinataires?|bonus|recharge|option)\b/#
            let value = detail.valeur.amount
            guard !context.contains(excluded), !context.contains("sms+"), !value.contains("mms") else { return nil }
            let pair = value.wholeMatch(of: #/(.+?) *(?:\/| sur ) *(.+)/#)
            let amount = (pair.map { String($0.1) } ?? value)
                .replacing(#/ (?:envoyes?|utilisee?s?|consommee?s?|emis)$/#, with: "")
            guard let used = units(amount, context: context) else { return nil }

            var limits = pair.map { [quota(String($0.2), context: context)] } ?? []
            if let reference = detail.valeurRef, !reference.isEmpty {
                limits.append(quota(reference.amount, context: context))
            }
            let unlimited = self == .sms ? #/\bsms(?: nationaux)? illimites?\b/# : #/\b(?:appels?|voix)(?: nationaux)? illimitee?s?\b/#
            if context.contains(unlimited) { limits.append(.unlimited) }
            // Only a label on this very row can supply a numeric allowance.
            if let label = detail.libelle.map(normalized),
               let match = label.firstMatch(of: #/\b(?:quota|limite|plafond|forfait)(?: de)? *[:=]? *([0-9].*)$/#) {
                let local = quota(String(match.1), context: context)
                if local != .unknown { limits.append(local) }
            }
            let first = limits.first ?? .unknown
            return CommunicationMeter(used: used, quota: limits.allSatisfy { $0 == first } ? first : .unknown)
        }

        func quota(_ value: String, context: String) -> CommunicationMeter.Quota {
            let amount = value.replacing(#/^(?:sur |\/ *|forfait (?:de )?)/#, with: "")
                .replacing(#/ *(?:\/ *mois|par mois)$/#, with: "")
                .replacing(#/ (?:au total|incluse?s?)$/#, with: "")
            let unlimited = amount.replacing(self == .sms ? #/^sms /# : #/^appels? /#, with: "")
            if unlimited.wholeMatch(of: #/(?:illimitee?s?|sans limite|∞)/#) != nil { return .unlimited }
            let quantity = self == .calls ? amount.replacing(#/ d['’]appels?$/#, with: "") : amount
            guard let limit = units(quantity, context: context), limit > 0 else { return .unknown }
            return .limited(limit)
        }

        private func units(_ text: String, context: String) -> Int? {
            switch self {
            case .sms:
                guard let count = text.wholeMatch(of: #/([0-9]+(?: [0-9]{3})*)(?: *(?:sms|textos?))?/#)
                else { return nil }
                return Int(count.1.replacing(" ", with: ""))
            case .calls:
                if let time = text.wholeMatch(of: #/([0-9]{1,12}):([0-5][0-9]):([0-5][0-9])/#),
                   let hours = Int(time.1), let minutes = Int(time.2), let seconds = Int(time.3) {
                    return hours * 3600 + minutes * 60 + seconds
                }
                if let time = text.wholeMatch(of: #/([0-9]{1,12}) *h *([0-5][0-9])/#),
                   let hours = Int(time.1), let minutes = Int(time.2) {
                    return hours * 3600 + minutes * 60
                }
                if let number = text.wholeMatch(of: #/[0-9]{1,12}/#).flatMap({ Int($0.output) }) {
                    if number == 0 { return 0 }
                    // A plain number could be a call count. Require an explicit time unit.
                    guard let unit = context.firstMatch(of: #/(?:\ben |\(|· )(heures?|h|minutes?|min|mn|secondes?|sec|s)\b/#)
                    else { return nil }
                    if unit.1.hasPrefix("h") { return number * 3600 }
                    return unit.1.hasPrefix("m") ? number * 60 : number
                }
                let duration = #/(?:([0-9]{1,12}) *(?:heures?|h) *)?(?:([0-9]{1,12}) *(?:minutes?|min|mn|m) *)?(?:([0-9]{1,12}) *(?:secondes?|sec|s))?/#
                guard !text.isEmpty, let parts = text.wholeMatch(of: duration) else { return nil }
                let hours = parts.1.flatMap { Int($0) } ?? 0
                let minutes = parts.2.flatMap { Int($0) } ?? 0
                let seconds = parts.3.flatMap { Int($0) } ?? 0
                guard parts.1 == nil || minutes < 60,
                      (parts.1 == nil && parts.2 == nil) || seconds < 60 else { return nil }
                return hours * 3600 + minutes * 60 + seconds
            }
        }
    }

    private struct Quantity {
        let value: Double
        let factor: Double?

        func gigabytes(defaultingTo unit: Double?) -> Double? {
            guard let factor = factor ?? unit else { return nil }
            let volume = value * factor
            return volume.isFinite && volume > 0 ? volume : nil
        }

        static func parse(_ text: String) -> Quantity? {
            let volume = #/([0-9]+(?: [0-9]{3})*(?:[.,][0-9]+)?) *([kmgt][ob])?(?: *(?:utilis|consomm)ee?s?)?/#
            guard let match = text.wholeMatch(of: volume),
                  let number = Double(match.1.replacing(" ", with: "").replacing(",", with: "."))
            else { return nil }
            return Quantity(value: number, factor: match.2.flatMap(conversion))
        }

        static func limit(_ text: String, labeled: Bool = false) -> Quantity? {
            // The first volume is the current tier in Suivi conso. The second is
            // the maximum possible upgrade, not the current included volume.
            if !labeled, let pair = text.wholeMatch(of: #/(.+) ajustable jusqu['’]a (.+)/#),
               let current = parse(String(pair.1)), let maximum = parse(String(pair.2)),
               let included = current.gigabytes(defaultingTo: nil),
               let ceiling = maximum.gigabytes(defaultingTo: nil), included <= ceiling {
                return current
            }
            var amount = text
            if let marker = text.firstMatch(of: #/\b(?:limite|forfait|plafond|quota|enveloppe)(?: (?:internet|data|mobile|de))* *[:=]? *([0-9].*)$/#) {
                let prefix = text[..<marker.range.lowerBound]
                guard !prefix.contains(#/[0-9]|\b(?:hors|sans|bonus|recharge)\b/#),
                      !text.contains(#/\b(?:utilis|consomm)ee?s?\b/#) else { return nil }
                amount = String(marker.1)
            } else if labeled {
                return nil
            }
            amount = amount.replacing(#/^(?:sur |\/ *)/#, with: "")
                .replacing(#/ *(?:\/ *mois|par mois)$/#, with: "")
                .replacing(#/ *(?:au total|incluse?s?|max\.?)$/#, with: "")
            return parse(amount)
        }
    }

    private static func labeledLimit(for detail: Report.Detail, in section: Report.Section,
                                     category: Report.Category, labels: [String]) -> Double? {
        // A shared heading could describe another meter, especially for roaming.
        let area = Coverage(normalized(labels.joined(separator: " ")))
        guard area != .mixed else { return nil }
        var candidates = [detail.libelle]
        if section.detais.count == 1 {
            candidates.append(section.libelle)
            if category.sousCategories.count == 1 { candidates.append(category.libelle) }
        }
        let limits = candidates.enumerated().compactMap { index, label -> Double? in
            guard let text = label.map(normalized), index == 0 || Coverage(text) == area else { return nil }
            return Quantity.limit(text, labeled: true)?.gigabytes(defaultingTo: nil)
        }
        return Set(limits).count == 1 ? limits.first : nil
    }

    private static func conversion(_ unit: Substring) -> Double? {
        switch unit {
        case "ko", "kb": return 0.000_001
        case "mo", "mb": return 0.001
        case "go", "gb": return 1
        case "to", "tb": return 1_000
        default: return nil
        }
    }

    private static func unitInLabels(_ labels: [String]) -> Double? {
        for label in labels.reversed() {
            // Explicit headings such as “Internet (Mo)” or “en Go”, not plan names like “100 Go”.
            if let match = normalized(label).firstMatch(of: #/(?:^|\ben |[\(\[])([kmgt][ob])\b/#) {
                return conversion(match.1)
            }
        }
        return nil
    }

    fileprivate static func normalized(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr_FR"))
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private static func title(for labels: [String]) -> String {
        var parts: [String] = []
        var seen = Set<String>()
        for label in labels {
            // Avoid making a meter's identity depend on changing amounts or phone numbers.
            guard !label.contains("@") else { continue }
            let part = label
                .replacing(#/(?i)\b(?:en )?[kmgt][ob]\b/#, with: "")
                .replacing(#/(?i)[0-9]+(?:[.,][0-9]+)?\s*(?:[kmgt][ob])?/#, with: "")
                .split(whereSeparator: \.isWhitespace).joined(separator: " ")
                .trimmingCharacters(in: .alphanumerics.inverted)
            let key = normalized(part)
            if !key.isEmpty, !["consommation", "consommations", "suivi conso", "utilises", "consommes"].contains(key),
               seen.insert(key).inserted {
                parts.append(String(part.prefix(64)))
            }
        }
        return parts.isEmpty ? "Internet" : parts.joined(separator: " · ")
    }

    private static func priority(_ meter: UsageMeter) -> Int {
        let words = Set(meter.id.split { !$0.isLetter }.map(String.init))
        if !words.isDisjoint(with: ["ue", "eu", "europe", "dom", "etranger", "international", "roaming"]) {
            return 2
        }
        return words.isDisjoint(with: ["france", "metropole", "metropolitaine", "national"]) ? 1 : 0
    }
}
