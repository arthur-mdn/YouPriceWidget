import SwiftUI
import WidgetKit

/// Couleurs sRGB communes à l’app, à ses aperçus et à l’extension.
enum Palette {
    static let blue = rgb(0x3199FF)
    static let sky = rgb(0x99CCFF)
    static let mist = rgb(0xCDE6FE)
    static let ink = rgb(0x072442)
    static let midnight = rgb(0x04172C)
    static let link = rgb(0x0564BC)
    static let deepBlue = rgb(0x0B427C)
    static let destructive = rgb(0xBD2434)

    static func tint(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? sky : link
    }

    static func caption(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? rgb(0xC5CFDE) : ink.opacity(0.78)
    }

    static func canvas(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? rgb(0x0D1016) : rgb(0xF5FAFF)
    }

    static func surface(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? rgb(0x222833) : mist.opacity(0.55)
    }

    private static func rgb(_ hex: UInt32) -> Color {
        Color(.sRGB, red: Double(hex >> 16) / 255,
              green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255)
    }
}

/// Même contenu dans le widget et dans l’aperçu de l’app.
struct ConsoCard: View {
    let snapshot: WidgetSnapshot
    let date: Date
    let compact: Bool
    var gaugeMode: GaugeMode = .used
    var counter: WidgetCounter = .internet

    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.redactionReasons) private var redaction
    @Environment(\.colorScheme) private var scheme

    struct Background: View {
        @Environment(\.colorScheme) private var scheme
        @Environment(\.widgetRenderingMode) private var renderingMode

        var body: some View {
            if scheme == .dark {
                Palette.deepBlue
            } else {
                renderingMode == .fullColor ? Palette.mist : Palette.blue
            }
        }
    }

    static var background: some View { Background() }

    private var isLight: Bool { renderingMode == .fullColor && scheme == .light }
    private var foreground: Color { isLight ? .black : .white }
    private var gaugeFill: Color { isLight ? Palette.link : .white }
    private var captionWeight: Font.Weight { isLight ? .semibold : .medium }
    private var labelWeight: Font.Weight { isLight ? .bold : .semibold }

    private var accent: Color {
        guard renderingMode == .fullColor else { return .white }
        return isLight ? foreground : Palette.sky
    }
    private var secondary: Color {
        guard renderingMode == .fullColor else { return .white.opacity(0.82) }
        return isLight ? foreground : Palette.mist
    }
    private var track: Color {
        guard renderingMode == .fullColor else { return .white.opacity(0.2) }
        return scheme == .dark ? Palette.sky.opacity(0.28) : Palette.sky
    }
    private var badge: Color {
        guard renderingMode == .fullColor else { return .white.opacity(0.1) }
        return scheme == .dark ? Palette.sky.opacity(0.17) : .white
    }
    private var warning: Color {
        guard renderingMode == .fullColor else { return .white }
        return isLight ? foreground : Color(red: 1, green: 0.8, blue: 0.55)
    }

    private var selected: CounterReading? { CounterReading(counter, in: snapshot) }
    private var quota: UsageQuota? { selected.flatMap(UsageQuota.init) }
    private var hasRing: Bool { !compact && quota != nil }
    private var isRoaming: Bool { snapshot.roaming != nil }
    private var hasUsage: Bool { snapshot.meter != nil || snapshot.sms != nil || snapshot.calls != nil }
    private var hasOverview: Bool {
        if hasUsage { return true }
        guard isRoaming, snapshot.updatedAt != nil else { return false }
        return WidgetCounter.allCases.contains { RoamingAllowance($0, in: snapshot.roaming) != nil }
    }

    private var notice: String? {
        if snapshot.issue == .selectMeter { return "Internet à choisir" }
        return snapshot.issue?.shortTitle ?? (snapshot.isStale(at: date) ? "À actualiser" : nil)
    }

    private var showDay: Bool {
        guard let stamp = snapshot.updatedAt else { return true }
        return notice != nil || !Calendar.current.isDate(stamp, inSameDayAs: date)
    }

    // Garder de la place pour la date et l’alerte sur les relevés anciens.
    private var titleSize: CGFloat {
        if hasRing { return showDay ? 15 : 16 }
        if isLight && !showDay { return compact ? 13.5 : 16 }
        return compact ? 12.5 : 14
    }

    private var statusSize: CGFloat {
        if isLight && !showDay { return compact ? 12 : 13.5 }
        return compact ? 11 : 12
    }

    var body: some View {
        GeometryReader { geo in
            let inset: CGFloat = geo.size.height < 155 ? 12 : (isLight || counter == .all ? 14 : 16)
            let side = max(0, min(geo.size.height - 2 * inset, geo.size.width * (hasRing ? 0.37 : 0.35)))
            HStack(spacing: inset) {
                VStack(alignment: .leading, spacing: 0) {
                    header(width: geo.size.width)
                    Spacer(minLength: 3)
                    if counter == .all && hasOverview {
                        overview
                        Spacer(minLength: 3)
                        status(width: geo.size.width)
                    } else if let meter = selected {
                        reading(meter)
                        Spacer(minLength: 3)
                        status(width: geo.size.width)
                    } else if isRoaming && snapshot.updatedAt != nil {
                        missingRoamingUsage
                        Spacer(minLength: 3)
                        status(width: geo.size.width)
                    } else if snapshot.updatedAt != nil && snapshot.issue == nil {
                        Text(counter.title).font(.headline)
                        Text("Non renseigné")
                            .font(.system(size: 15, weight: captionWeight))
                            .foregroundStyle(secondary)
                        Spacer(minLength: 3)
                        status(width: geo.size.width)
                    } else {
                        prompt(snapshot.issue ?? .signedOut)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                if !compact && counter != .all {
                    symbol.frame(width: side, height: side)
                }
            }
            .padding(inset)
            .foregroundStyle(foreground)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .fontDesign(.rounded)
        }
        .accessibilityElement(children: .combine)
        .privacySensitive()
    }

    private func header(width: CGFloat) -> some View {
        HStack(spacing: compact ? 4 : 6) {
            let line = snapshot.lineLabel
            let suffix = (line ?? "").drop(while: { $0 == "•" || $0 == " " })
            // Laisser assez de place quand deux lignes ont les mêmes quatre derniers chiffres.
            let longNumber = line?.hasPrefix("•") == true && suffix.count > 5
            let narrow = compact || width < 320
            let showZone = isRoaming && counter == .all && hasOverview && (!compact || showDay)
            let tight = (narrow && longNumber) || (showZone && compact && width < 155)
            let showSignal = line == nil || (!narrow && !longNumber)
            let enlarged = isLight && !tight
            let brandSize: CGFloat = (compact ? 11 : 13) + (enlarged ? 1 : 0)
            let numberSize: CGFloat = (compact ? 10.5 : 11.5) + (enlarged ? 1.5 : 0)
            if showSignal {
                Image(systemName: "cellularbars")
                    .font(.system(size: compact ? 9 : 11, weight: .bold))
                    .foregroundStyle(isLight ? Palette.blue : accent)
                    .widgetAccentable()
                    .accessibilityHidden(true)
            }
            Text(showZone ? (compact ? "UE et DOM" : "YouPrice · UE et DOM") : "YouPrice")
                .font(.system(size: showZone && compact && tight ? 10 : brandSize, weight: .bold))
                .foregroundStyle(accent)
                .fixedSize()
            if let line {
                let masked = line.hasPrefix("•")
                let mask = tight ? "" : "•• "
                let display = (masked ? mask + suffix : line).replacing(" ", with: "\u{2009}")
                HStack(spacing: 3) {
                    if masked {
                        Image(systemName: "phone.fill")
                            .font(.system(size: numberSize * 0.82, weight: .semibold))
                    }
                    Text(display)
                        .monospacedDigit()
                        .font(.system(size: numberSize, weight: labelWeight))
                        .truncationMode(.head)
                        .minimumScaleFactor(0.65)
                }
                .foregroundStyle(secondary)
                .padding(.horizontal, tight ? 3 : (compact ? 5 : 6))
                .padding(.vertical, 3)
                .background(badge, in: Capsule())
                .frame(maxWidth: .infinity, alignment: .trailing)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(masked ? "Numéro de téléphone masqué, se terminant par \(suffix)" : line)
            }
        }
    }

    private func formatted(_ value: CounterReading.Amount, size: CGFloat, unitScale: CGFloat = 0.58) -> Text {
        let number = Text(value.number)
            .font(.system(size: size, weight: .bold, design: .rounded))
        guard !value.unit.isEmpty else { return number }
        let suffix = Text(" " + value.unit)
            .font(.system(size: size * unitScale, weight: .bold, design: .rounded))
        return Text("\(number)\(suffix)")
    }

    // Une ligne par service, toujours dans l’ordre consommation / plafond.
    private var overview: some View {
        VStack(spacing: 0) {
            overviewRow(.internet)
            Spacer(minLength: 2)
            overviewRow(.sms)
            Spacer(minLength: 2)
            overviewRow(.calls)
        }
        .padding(.vertical, showDay ? 0 : 5)
        .frame(maxHeight: .infinity)
    }

    private func overviewRow(_ kind: WidgetCounter) -> some View {
        let meter = CounterReading(kind, in: snapshot)
        let allowance = meter == nil ? RoamingAllowance(kind, in: snapshot.roaming) : nil
        let title = !isRoaming && kind == .internet ? meter?.title ?? kind.title : kind.title
        let size: CGFloat = compact ? (notice == nil ? 17 : 15) : 19
        return HStack(spacing: compact ? 6 : 9) {
            Image(systemName: kind.icon)
                .font(.system(size: compact ? 12 : 13, weight: .semibold))
                .foregroundStyle(isLight ? Palette.link : accent)
                .widgetAccentable()
                .frame(width: compact ? 17 : 20)
            if !compact {
                Text(title)
                    .font(.system(size: 14, weight: labelWeight))
                    .foregroundStyle(secondary)
                Spacer(minLength: 0)
            }
            if meter != nil || allowance != nil {
                let quota = meter.flatMap(UsageQuota.init)
                let over = quota?.isOver == true && redaction.isEmpty
                let limit = meter?.unlimited == true ? (compact ? "∞" : "Illimité")
                    : quota?.limitText ?? allowance?.text(compact: compact) ?? "—"
                let amount = meter.map { $0.amount($0.used) } ?? CounterReading.Amount(number: "—")
                let value = formatted(amount, size: size, unitScale: 0.79)
                let sms = Text(compact && kind == .sms ? " SMS" : "")
                    .font(.system(size: size * 0.77, weight: labelWeight, design: .rounded))
                let detail = Text(" / " + limit)
                    .font(.system(size: size * 0.77, weight: labelWeight, design: .rounded))
                    .foregroundColor(secondary)
                Text("\(value)\(sms)\(detail)")
                    .foregroundStyle(over ? warning : foreground)
                    .minimumScaleFactor(0.58)
                    .layoutPriority(1)
            } else {
                Text(compact ? kind.title + "  —" : "Non renseigné")
                    .font(.system(size: 13, weight: captionWeight))
                    .foregroundStyle(secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(meter?.usageDescription ?? allowance.map {
            "Consommation non publiée, " + $0.label(for: kind)
        } ?? "Non renseigné")
    }

    private var missingRoamingUsage: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(counter.roamingTitle)
                .font(.system(size: titleSize, weight: labelWeight))
                .foregroundStyle(secondary)
            if let allowance = RoamingAllowance(counter, in: snapshot.roaming) {
                Text(allowance.label(for: counter))
                    .font(.system(size: compact ? 19 : 23, weight: .bold))
            }
            Text("Conso non publiée")
                .font(.system(size: compact ? 12 : 14, weight: captionWeight))
                .foregroundStyle(secondary)
        }
    }

    private func reading(_ meter: CounterReading) -> some View {
        VStack(alignment: .leading, spacing: hasRing && !showDay ? 4 : 1) {
            Text(meter.title.replacing(" (", with: "\u{00a0}("))
                .font(.system(size: titleSize, weight: hasRing ? .bold : captionWeight))
                .foregroundStyle(hasRing ? foreground : secondary)
                .lineLimit(2)
                .truncationMode(.middle)

            if let quota {
                amounts(quota)
            } else {
                if counter == .calls {
                    formatted(meter.amount(meter.used), size: compact ? 31 : 36)
                        .minimumScaleFactor(0.55)
                } else {
                    amount(meter.amount(meter.used), suffix: meter.label(for: meter.used, mode: .used))
                }
            }
            if compact, let quota {
                usageBar(quota)
                    .frame(height: 7)
                    .padding(.top, showDay ? 2 : 6)
            } else if quota == nil && (counter != .internet || isRoaming) {
                Label(meter.unlimited ? "Forfait illimité" : "Plafond inconnu",
                      systemImage: meter.unlimited ? "infinity" : "questionmark.circle")
                    .font(.system(size: compact ? 12 : 14, weight: captionWeight))
                    .foregroundStyle(accent)
                    .padding(.top, 3)
            } else if compact && snapshot.issue == nil {
                Label("Forfait à préciser", systemImage: "slider.horizontal.3")
                    .font(.system(size: 11, weight: captionWeight))
                    .foregroundStyle(accent)
            }
        }
    }

    private func amount(_ value: CounterReading.Amount, suffix: String) -> some View {
        let number = formatted(value, size: compact ? 33 : 38)
        let detail = Text(" " + suffix)
            .font(.system(size: compact ? 13 : (isLight ? 17 : 16), weight: labelWeight, design: .rounded))
            .foregroundColor(secondary)
        return Text("\(number)\(detail)").minimumScaleFactor(0.42)
    }

    @ViewBuilder private func amounts(_ quota: UsageQuota) -> some View {
        let mode = compact ? gaugeMode : gaugeMode.other
        let (quantity, label) = quota.reading(for: mode)
        let value = quota.meter.amount(quantity)
        if compact && !showDay && (!quota.isOver || mode == .used) {
            amount(value, suffix: "/ " + quota.limitText)
                .accessibilityLabel("\(value.text) \(label) sur \(quota.limitText)")
        } else {
            if compact {
                if counter == .calls && !quota.isOver {
                    Text(mode == .remaining ? "Reste \(value.text)" : value.text)
                        .font(.system(size: 24, weight: .bold))
                        .minimumScaleFactor(0.6)
                } else {
                    amount(value, suffix: label)
                }
            } else {
                let detail = counter == .calls && mode == .remaining && !quota.isOver
                    ? "Il reste " + value.text : value.text + " " + label
                Text(detail)
                    .font(.system(size: showDay ? 14 : 15, weight: .medium))
                    .foregroundStyle(isLight ? Palette.ink : secondary)
            }
            if showDay || compact {
                Text(quota.allowanceLabel)
                    .font(.system(size: statusSize, weight: captionWeight))
                    .foregroundStyle(secondary)
            }
        }
    }

    @ViewBuilder private var symbol: some View {
        if let quota {
            gaugeRing(quota)
        } else if counter == .internet && !isRoaming && snapshot.meter != nil && snapshot.issue == nil {
            VStack(spacing: 6) {
                Image(systemName: "slider.horizontal.3").font(.title2)
                Text("Forfait à préciser")
                    .font(.system(size: 13, weight: labelWeight))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .padding(.horizontal, 12)
            }
            .foregroundStyle(accent)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(badge, in: Circle())
        } else {
            Circle()
                .fill(badge)
                .overlay {
                    Image(systemName: selected != nil || snapshot.issue == nil ? counter.icon : actionIcon)
                        .font(.system(size: 36, weight: .medium))
                        .foregroundStyle(accent)
                        .widgetAccentable()
                }
                .accessibilityHidden(true)
        }
    }

    private var actionIcon: String {
        switch snapshot.issue {
        case .signedOut, .expired, .locked: "lock.fill"
        case .selectLine, .selectMeter, .noLines: "simcard.2.fill"
        case .offline: "wifi.slash"
        case nil: "antenna.radiowaves.left.and.right"
        default: "exclamationmark.circle"
        }
    }

    private func usageBar(_ quota: UsageQuota) -> some View {
        // La confidentialité de SwiftUI masque les textes, pas les formes des jauges.
        let progress = redaction.isEmpty ? quota.fraction(for: gaugeMode) : 0
        return GeometryReader { geo in
            ZStack(alignment: .leading) {
                Rectangle().fill(track)
                Capsule()
                    .fill(quota.isOver ? warning : gaugeFill)
                    .frame(width: geo.size.width * progress)
                    .widgetAccentable()
            }
            .clipShape(Capsule())
        }
        .accessibilityHidden(true)
    }

    private func gaugeRing(_ quota: UsageQuota) -> some View {
        let progress = redaction.isEmpty ? quota.fraction(for: gaugeMode) : 0
        let (quantity, label) = quota.reading(for: gaugeMode)
        let value = quota.meter.amount(quantity)
        let over = redaction.isEmpty && quota.isOver
        return GeometryReader { geo in
            let side = geo.size.width
            let stroke = side * 0.085
            ZStack {
                Circle().stroke(track, lineWidth: stroke)
                if progress > 0 {
                    // Déduire les deux bouts arrondis pour ne pas fermer l’anneau avant 100 %.
                    let cap = progress == 1 ? 0 : min(progress * 0.49, stroke / (2 * .pi * (side - stroke)))
                    Circle()
                        .trim(from: cap, to: progress - cap)
                        .stroke(over ? warning : gaugeFill, style: StrokeStyle(lineWidth: stroke, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .widgetAccentable()
                }
                VStack(spacing: 0) {
                    if over {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 14, weight: .bold))
                    }
                    formatted(value, size: side * 0.26, unitScale: 0.7)
                        .minimumScaleFactor(0.4)
                        .foregroundStyle(over ? warning : foreground)
                    Text(label)
                        .font(.system(size: 14, weight: .semibold))
                }
                .foregroundStyle(over ? warning : secondary)
                .padding(.horizontal, stroke * 1.25)
            }
            .padding(stroke / 2)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(value.text) \(label)")
        .accessibilityValue(quota.isOver ? "Dépassement" : quota.percentage(for: gaugeMode))
    }

    private func status(width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if let notice {
                Text("\(Image(systemName: "exclamationmark.triangle.fill")) \(notice)")
                    .fontWeight(labelWeight)
                    .foregroundStyle(warning)
            }
            HStack(spacing: isLight ? 7 : 4) {
                if counter == .all && hasOverview && !showDay {
                    if compact && isRoaming {
                        Text("UE et DOM")
                            .fontWeight(labelWeight)
                            .foregroundStyle(accent)
                    } else if compact, let meter = snapshot.meter {
                        Text(meter.shortTitle == "Internet en France" ? "France" : meter.shortTitle)
                            .fontWeight(labelWeight)
                            .foregroundStyle(accent)
                    } else if !compact {
                        Text(hasUsage ? "Consommé / forfait" : "Conso non publiée")
                            .foregroundStyle(accent)
                    }
                    Spacer(minLength: 0)
                } else if let quota, !showDay {
                    Text(compact ? quota.usageLabel(for: gaugeMode) : quota.allowanceLabel)
                        .fontWeight(compact ? labelWeight : .medium)
                        .foregroundStyle(quota.isOver && redaction.isEmpty ? warning : accent)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if let stamp = snapshot.updatedAt {
                    let time = stamp.formatted(.dateTime.locale(Locale(identifier: "fr_FR")).hour().minute())
                    let day = stamp.formatted(.dateTime.day(.twoDigits).month(.twoDigits).locale(Locale(identifier: "fr_FR")))
                    HStack(spacing: 4) {
                        if showDay || (compact ? !isLight : width >= 292) {
                            Image(systemName: "clock")
                        }
                        Text(showDay ? "\(day) \(time)" : time).monospacedDigit()
                    }
                    .fontWeight(.medium)
                    .foregroundStyle(isLight ? Palette.ink : secondary)
                    .fixedSize()
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text("Relevé du \(stamp.formatted(date: .abbreviated, time: .shortened))"))
                }
            }
        }
        .font(.system(size: statusSize, weight: captionWeight))
        .foregroundStyle(secondary)
    }

    @ViewBuilder private func prompt(_ issue: PortalError) -> some View {
        Text(issue.shortTitle)
            .font(.system(size: compact ? 19 : 23, weight: .bold))
            .lineLimit(2)
        Spacer(minLength: 3)
        HStack(spacing: 4) {
            Text(issue.actionLabel)
            Image(systemName: "arrow.up.right").accessibilityHidden(true)
        }
        .font(.system(size: compact ? 13 : 15, weight: labelWeight))
        .foregroundStyle(accent)
        .widgetAccentable()
    }
}
