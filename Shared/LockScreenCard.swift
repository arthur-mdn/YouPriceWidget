import SwiftUI
import WidgetKit

/// Données d’un service, communes aux deux formats de l’écran verrouillé.
struct LockScreenReading {
    let kind: WidgetCounter
    let amount: CounterReading.Amount
    let caption: String
    let limit: String?
    let fraction: Double?
    let over: Bool
    let spoken: String

    init(_ kind: WidgetCounter, snapshot: WidgetSnapshot, mode: GaugeMode) {
        self.kind = kind
        guard let reading = CounterReading(kind, in: snapshot) else {
            let allowance = RoamingAllowance(kind, in: snapshot.roaming)
            amount = .init(number: "—")
            limit = allowance?.text(compact: true)
            caption = allowance.map { $0 == .unlimited ? "∞" : "/ " + $0.text(compact: true) } ?? "Absent"
            fraction = nil
            over = false
            spoken = "Consommation non publiée" + (allowance.map { ", " + $0.label(for: kind) } ?? "")
            return
        }
        if let quota = UsageQuota(reading) {
            let (value, label) = quota.reading(for: mode)
            amount = reading.amount(value)
            caption = label
            limit = quota.limitText
            fraction = quota.fraction(for: mode)
            over = quota.isOver
            spoken = mode == .remaining && !quota.isOver
                ? amount.text + " " + label + " sur " + quota.limitText
                : reading.usageDescription
        } else {
            amount = reading.amount(reading.used)
            caption = reading.unlimited ? "∞" : reading.label(for: reading.used, mode: .used)
            limit = reading.unlimited ? "∞" : nil
            fraction = nil
            over = false
            spoken = reading.usageDescription
        }
    }

    var detail: String {
        if fraction != nil, let limit {
            if over { return caption == "de plus" ? "Au-delà de " + limit : "Sur " + limit }
            return caption.prefix(1).uppercased() + caption.dropFirst() + " sur " + limit
        }
        if limit == "∞" { return "Illimité" }
        if let limit { return "Forfait " + limit }
        return amount.number == "—" ? "Non renseigné" : "Plafond inconnu"
    }

    // Dans le rond, indiquer le plafond uniquement si la consommation manque.
    var compactText: String {
        if amount.number == "—", let limit { return "—/" + limit }
        return amount.text
    }
}

struct LockScreenCard: View {
    let snapshot: WidgetSnapshot
    let date: Date
    let circular: Bool
    let gaugeMode: GaugeMode
    let counter: WidgetCounter

    @Environment(\.redactionReasons) private var redaction

    private var zone: String { (snapshot.isDemo ? "Démo, " : "") + (snapshot.roaming == nil ? "France" : "UE et DOM") }
    private var notice: String? {
        snapshot.issue?.shortTitle ?? (snapshot.isStale(at: date) ? "À actualiser" : nil)
    }

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            Group {
                if !redaction.isEmpty {
                    Image(systemName: "lock.fill")
                        .accessibilityLabel("YouPrice")
                } else if !snapshot.hasReadings, let issue = snapshot.issue {
                    prompt(issue)
                } else if counter == .all {
                    overview(side: side)
                } else {
                    let reading = LockScreenReading(counter, snapshot: snapshot, mode: gaugeMode)
                    single(reading, side: side)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel([counter.title, zone, notice].compactMap { $0 }.joined(separator: ", "))
                        .accessibilityValue(reading.spoken)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: circular ? .center : .leading)
            .lineLimit(1)
            .minimumScaleFactor(0.65)
            .fontDesign(.rounded)
            .monospacedDigit()
        }
        .privacySensitive()
    }

    @ViewBuilder private func single(_ reading: LockScreenReading, side: CGFloat) -> some View {
        if circular {
            ZStack {
                dial(reading)
                VStack(spacing: 0) {
                    HStack(spacing: 2) {
                        if snapshot.isDemo { Text("Démo").font(.system(size: side * 0.13, weight: .semibold)) }
                        Image(systemName: counter.icon)
                        if notice != nil || reading.over { Image(systemName: "exclamationmark.triangle.fill") }
                    }
                    .font(.system(size: side * 0.16, weight: .semibold))
                    amount(reading, size: side * 0.29)
                    Text(reading.caption)
                        .font(.system(size: side * (reading.caption == "∞" ? 0.22 : 0.15), weight: .semibold))
                        .frame(maxWidth: side * 0.56)
                }
                .padding(.horizontal, side * 0.14)
            }
            .frame(width: side, height: side)
        } else {
            HStack(spacing: 8) {
                ZStack {
                    dial(reading)
                    Image(systemName: reading.over ? "exclamationmark.triangle.fill" : counter.icon)
                        .font(.system(size: side * 0.32, weight: .semibold))
                }
                .frame(width: side * 0.77, height: side * 0.77)
                VStack(alignment: .leading, spacing: 0) {
                    let area = snapshot.roaming == nil ? "France" : "UE/DOM"
                    Text((snapshot.isDemo ? "Démo" : counter.title) + " · " + area)
                        .font(.system(size: side * 0.20, weight: .semibold))
                    amount(reading, size: side * 0.37)
                    if let notice {
                        Text("\(Image(systemName: "exclamationmark.triangle.fill")) \(notice)")
                    } else {
                        Text(reading.detail)
                    }
                }
                .font(.system(size: side * 0.20, weight: .medium))
            }
        }
    }

    @ViewBuilder private func dial(_ reading: LockScreenReading) -> some View {
        if let fraction = reading.fraction {
            GeometryReader { geo in
                let stroke = geo.size.width * 0.075
                ZStack {
                    Circle().strokeBorder(.primary.opacity(0.24), lineWidth: stroke)
                    if fraction > 0 {
                        let cap = fraction == 1 ? 0 : min(fraction * 0.49, stroke / (2 * .pi * (geo.size.width - stroke)))
                        Circle().trim(from: cap, to: fraction - cap)
                            .stroke(style: StrokeStyle(lineWidth: stroke, lineCap: .round))
                            .padding(stroke / 2)
                            .rotationEffect(.degrees(-90))
                            .widgetAccentable()
                    }
                }
            }
        } else {
            Circle().fill(.primary.opacity(0.14))
        }
    }

    private func amount(_ reading: LockScreenReading, size: CGFloat) -> some View {
        let value = Text(reading.amount.number).font(.system(size: size, weight: .bold))
        let unit = Text(reading.amount.unit.isEmpty ? "" : " " + reading.amount.unit)
            .font(.system(size: size * 0.66, weight: .bold))
        return Text("\(value)\(unit)").minimumScaleFactor(0.38)
    }

    private func overview(side: CGFloat) -> some View {
        VStack(spacing: 0) {
            if snapshot.isDemo {
                Text("Démo").font(.system(size: side * 0.14, weight: .semibold))
            }
            ForEach([WidgetCounter.internet, .sms, .calls], id: \.self) { kind in
                let reading = LockScreenReading(kind, snapshot: snapshot, mode: .used)
                HStack(spacing: circular ? 2 : 4) {
                    let warning = reading.over || (kind == .internet && notice != nil)
                    Image(systemName: warning ? "exclamationmark.triangle.fill" : kind.icon)
                        .font(.system(size: side * (circular ? 0.13 : 0.19), weight: .semibold))
                        .frame(width: side * (circular ? 0.16 : 0.25))
                    if circular {
                        Text(reading.compactText)
                            .minimumScaleFactor(0.46)
                    } else {
                        Text(kind == .internet && snapshot.roaming != nil ? "UE/DOM" : kind.title)
                            .font(.system(size: side * 0.20, weight: .medium))
                            .frame(width: side * 0.72, alignment: .leading)
                        Spacer(minLength: 0)
                        let limit = Text(" / " + (reading.limit ?? "—"))
                            .font(.system(size: side * 0.19, weight: .medium))
                            .foregroundColor(.primary.opacity(0.8))
                        Text("\(reading.amount.text)\(limit)")
                            .minimumScaleFactor(0.5)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(kind.title + ", " + zone)
                .accessibilityValue(reading.spoken)
            }
        }
        .font(.system(size: side * (circular ? 0.17 : 0.215), weight: .bold))
        .frame(width: circular ? side * 0.76 : nil)
        .accessibilityElement(children: .combine)
        .accessibilityHint(notice ?? "")
    }

    private func prompt(_ issue: PortalError) -> some View {
        VStack(alignment: circular ? .center : .leading, spacing: 3) {
            Image(systemName: issue.needsLogin || issue == .locked ? "lock.fill" : "exclamationmark.circle")
            Text(circular ? "YouPrice" : issue.shortTitle)
                .font(.system(size: circular ? 11 : 14, weight: .bold))
            if !circular {
                Text(issue.actionLabel).font(.system(size: 12, weight: .medium))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(issue.shortTitle)
        .accessibilityHint(issue.actionLabel)
    }
}
