import Foundation

enum WidgetCounter: String, CaseIterable, Sendable {
    case internet, sms, calls, all

    var includesInternet: Bool { self == .internet || self == .all }

    var title: String {
        switch self {
        case .internet: "Internet"
        case .sms: "SMS"
        case .calls: "Appels"
        case .all: "Tous"
        }
    }

    var roamingTitle: String {
        self == .all ? "UE et DOM" : title + " · UE et DOM"
    }

    var icon: String {
        switch self {
        case .internet: "antenna.radiowaves.left.and.right"
        case .sms: "message.fill"
        case .calls: "phone.fill"
        case .all: "list.bullet"
        }
    }
}

// Une offre peut annoncer l’enveloppe UE et DOM avant de publier une consommation.
// Garder le plafond séparé du relevé évite de calculer un faux solde ou une jauge à zéro.
enum RoamingAllowance: Equatable {
    case limited(String)
    case unlimited

    init?(_ counter: WidgetCounter, in roaming: RoamingUsage?) {
        guard let roaming else { return nil }
        switch counter {
        case .internet:
            guard let limit = roaming.limitGB, limit.isFinite, limit > 0 else { return nil }
            self = .limited(DisplayVolume(limit).text)
        case .sms, .calls:
            switch counter == .sms ? roaming.smsQuota : roaming.callsQuota {
            case .unlimited:
                self = .unlimited
            case .limited(let limit) where limit > 0:
                self = .limited(CounterReading.amount(Double(limit), for: counter).text)
            default:
                return nil
            }
        case .all:
            return nil
        }
    }

    func text(compact: Bool) -> String {
        switch self {
        case .limited(let value): value
        case .unlimited: compact ? "∞" : "Illimité"
        }
    }

    func label(for counter: WidgetCounter) -> String {
        switch self {
        case .limited(let value): counter == .sms ? "\(value) SMS inclus" : "Forfait \(value)"
        case .unlimited: "Forfait illimité"
        }
    }
}

extension WidgetSnapshot {
    // Un widget SMS ou Appels est utilisable avant même le choix de la zone Internet.
    func forCounter(_ counter: WidgetCounter) -> Self {
        var result = self
        if !counter.includesInternet && issue == .selectMeter { result.issue = nil }
        return result
    }
}

/// Les calculs restent en Go. À zéro, garder l’unité du forfait.
struct DisplayVolume {
    let amount: Double
    let unit: String

    init(_ gigabytes: Double, limitGB: Double? = nil) {
        let reference = gigabytes == 0 ? (limitGB ?? 0) : gigabytes
        let inMegabytes = reference > 0 && reference < 1
        amount = inMegabytes ? gigabytes * 1_000 : gigabytes
        unit = inMegabytes ? "Mo" : "Go"
    }

    var number: String {
        if amount > 0 && amount < 0.01 { return "< 0,01" }
        return amount.formatted(.number.locale(Locale(identifier: "fr_FR")).precision(.fractionLength(0...2)))
    }

    var text: String {
        guard amount.isFinite, amount >= 0 else { return "—" }
        return number + " " + unit
    }
}

enum GaugeMode: String, CaseIterable, Sendable {
    case used, remaining

    var other: Self { self == .used ? .remaining : .used }

    func volumeLabel(for gigabytes: Double) -> String {
        // Accorder le libellé avec le nombre affiché, y compris après une soustraction.
        label(for: (DisplayVolume(gigabytes).amount * 100).rounded() / 100)
    }

    func label(for amount: Double) -> String {
        switch self {
        case .used: amount < 2 ? "utilisé" : "utilisés"
        case .remaining: amount < 2 ? "restant" : "restants"
        }
    }
}

// Tous les calculs se font dans l’unité d’origine (Go, messages ou secondes).
struct CounterReading {
    let counter: WidgetCounter
    let title: String
    let used: Double
    let limit: Double?
    let unlimited: Bool

    init?(_ counter: WidgetCounter, in snapshot: WidgetSnapshot) {
        self.counter = counter
        switch counter {
        case .internet:
            guard let meter = snapshot.meter else { return nil }
            title = snapshot.roaming != nil ? counter.roamingTitle : meter.shortTitle
            used = meter.usedGB
            limit = meter.limitGB
            unlimited = false
        case .sms, .calls:
            guard let meter = counter == .sms ? snapshot.sms : snapshot.calls else { return nil }
            title = snapshot.roaming != nil ? counter.roamingTitle : (counter == .sms ? "SMS" : "Temps d’appel")
            used = Double(meter.used)
            if case .limited(let maximum) = meter.quota { limit = Double(maximum) }
            else { limit = nil }
            unlimited = meter.quota == .unlimited
        case .all:
            return nil
        }
    }

    struct Amount {
        let number: String
        var unit = ""
        var text: String { unit.isEmpty ? number : number + " " + unit }
    }

    func amount(_ value: Double) -> Amount {
        Self.amount(value, for: counter, limit: limit)
    }

    fileprivate static func amount(_ value: Double, for counter: WidgetCounter, limit: Double? = nil) -> Amount {
        guard value.isFinite, value >= 0 else { return Amount(number: "—") }
        switch counter {
        case .internet:
            let volume = DisplayVolume(value, limitGB: limit)
            return Amount(number: volume.number, unit: volume.unit)
        case .sms:
            return Amount(number: value.formatted(.number.locale(Locale(identifier: "fr_FR"))))
        case .calls:
            guard let seconds = Int(exactly: value) else { return Amount(number: "—") }
            let h = seconds / 3600, m = seconds / 60 % 60, s = seconds % 60
            if h == 0 && m == 0 { return Amount(number: "\(s)", unit: "s") }
            if h == 0 && s == 0 { return Amount(number: "\(m)", unit: "min") }
            if h == 0 { return Amount(number: "\(m) min \(s)", unit: "s") }
            if s != 0 { return Amount(number: String(format: "%ld:%02ld:%02ld", h, m, s)) }
            if m == 0 { return Amount(number: "\(h)", unit: "h") }
            return Amount(number: String(format: "%ld h %02ld", h, m))
        case .all:
            return Amount(number: "—")
        }
    }

    func label(for value: Double, mode: GaugeMode) -> String {
        switch counter {
        case .sms where mode == .used: value < 2 ? "envoyé" : "envoyés"
        case .sms: mode.label(for: value)
        case .calls: mode == .used ? "utilisé" : "restant"
        default: mode.volumeLabel(for: value)
        }
    }

    var usageDescription: String {
        let value = amount(used).text
        if unlimited { return value + ", forfait illimité" }
        guard let quota = UsageQuota(self) else { return value + ", plafond inconnu" }
        return value + " sur " + quota.limitText + (quota.isOver ? ", dépassement" : "")
    }
}

struct UsageQuota {
    let meter: CounterReading
    let limit: Double
    private var used: Double { meter.used }

    init?(_ meter: CounterReading) {
        guard let limit = meter.limit, limit.isFinite, limit > 0,
              meter.used.isFinite, meter.used >= 0 else { return nil }
        self.meter = meter
        self.limit = limit
    }

    var isOver: Bool { used > limit }
    var limitText: String { meter.amount(limit).text }
    var allowanceLabel: String {
        meter.counter == .sms ? "\(limitText) SMS inclus" : "Forfait \(limitText)"
    }

    func reading(for mode: GaugeMode) -> (value: Double, label: String) {
        if mode == .remaining && isOver { return (used - limit, "de plus") }
        let value = mode == .used ? used : limit - used
        return (value, meter.label(for: value, mode: mode))
    }

    func fraction(for mode: GaugeMode) -> Double {
        // En dépassement, l’excédent affiché ne remplit pas la jauge du solde.
        let value = mode == .used ? used : limit - used
        return min(max(value / limit, 0), 1)
    }

    func percentage(for mode: GaugeMode) -> String {
        let fraction = fraction(for: mode)
        // Un arrondi ne doit pas faire croire que le forfait est intact ou épuisé.
        if fraction > 0 && fraction < 0.01 { return "< 1 %" }
        if fraction > 0.99 && fraction < 1 { return "> 99 %" }
        return "\(Int((fraction * 100).rounded())) %"
    }

    func usageLabel(for mode: GaugeMode) -> String {
        if isOver { return "Dépassement" }
        let count = (fraction(for: mode) * 100).rounded()
        return "\(percentage(for: mode)) \(mode.label(for: count))"
    }
}
