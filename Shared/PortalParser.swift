import Foundation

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
        guard let report = try? JSONDecoder().decode(Report.self, from: data) else {
            throw PortalError.invalidResponse
        }
        var meters: [UsageMeter] = []
        var occurrences: [String: Int] = [:]
        for category in report.categories {
            for section in category.sousCategories {
                for detail in section.detais {
                    let labels = [category.libelle, section.libelle, detail.libelle].compactMap { $0 }
                    guard let reading = detail.valeur.reading,
                          !labels.contains(where: describesBalance)
                    else { continue }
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
        return meters.sorted { priority($0) < priority($1) }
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

    private static func describesBalance(_ label: String) -> Bool {
        normalized(label).contains(#/\b(?:restante?s?|disponibles?|solde)\b/#)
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
