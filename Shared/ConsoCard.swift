import SwiftUI
import WidgetKit

/// Couleurs sRGB communes à Ma conso, à ses aperçus et à l’extension.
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

extension Double {
    var gigabytesText: String {
        guard isFinite, self >= 0 else { return "—" }
        if self > 0 && self < 0.01 { return "< 0,01 Go" }
        let value = formatted(.number.locale(Locale(identifier: "fr_FR")).precision(.fractionLength(0...2)))
        return value + " Go"
    }
}

/// Même contenu dans le widget et dans l’aperçu de l’app.
struct ConsoCard: View {
    let snapshot: WidgetSnapshot
    let date: Date
    let compact: Bool

    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.redactionReasons) private var redaction
    @Environment(\.colorScheme) private var scheme

    struct Background: View {
        @Environment(\.colorScheme) private var scheme

        var body: some View { scheme == .dark ? Palette.deepBlue : Palette.blue }
    }

    static var background: some View { Background() }

    private var foreground: Color {
        renderingMode == .fullColor && scheme == .light ? Palette.midnight : .white
    }
    private var accent: Color {
        guard renderingMode == .fullColor else { return .white }
        return scheme == .dark ? Palette.sky : Palette.ink
    }
    private var secondary: Color {
        guard renderingMode == .fullColor else { return .white.opacity(0.82) }
        return scheme == .dark ? Palette.mist : Palette.ink
    }
    private var track: Color {
        guard renderingMode == .fullColor else { return .white.opacity(0.2) }
        return scheme == .dark ? Palette.sky.opacity(0.28) : Palette.mist.opacity(0.50)
    }
    private var badge: Color {
        guard renderingMode == .fullColor else { return .white.opacity(0.1) }
        return scheme == .dark ? Palette.blue.opacity(0.16) : Palette.sky
    }
    private var warning: Color {
        guard renderingMode == .fullColor else { return .white }
        return scheme == .dark ? Color(red: 1, green: 0.8, blue: 0.55) : Palette.midnight
    }

    var body: some View {
        GeometryReader { geo in
            let inset: CGFloat = geo.size.height < 155 ? 12 : 16
            let side = min(geo.size.height - 2 * inset, geo.size.width * 0.355)
            HStack(spacing: inset) {
                if !compact {
                    symbol.frame(width: side, height: side)
                }
                VStack(alignment: .leading, spacing: 0) {
                    header
                    Spacer(minLength: 3)
                    if let meter = snapshot.meter {
                        reading(meter)
                        Spacer(minLength: 3)
                        status
                    } else {
                        prompt(snapshot.issue ?? .signedOut)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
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

    private var header: some View {
        HStack(spacing: 0) {
            if snapshot.lineLabel == nil {
                Image(systemName: "cellularbars")
                    .foregroundStyle(accent)
                    .widgetAccentable()
                    .padding(.trailing, 4)
                    .accessibilityHidden(true)
            }
            Text("YouPrice")
                .bold()
                .foregroundStyle(accent)
                .fixedSize()
            if let line = snapshot.lineLabel {
                let suffix = line.drop(while: { $0 == "•" || $0 == " " })
                let display = compact && line.hasPrefix("•") ? "••• \(suffix)" : line
                let grouped = display.replacing(" ", with: "\u{2009}")
                Text("\(Image(systemName: "phone.fill")) \(grouped)")
                    .font(.system(size: compact ? (suffix.count > 5 ? 9.5 : 11) : 13, weight: .medium))
                    .monospacedDigit()
                    .minimumScaleFactor(0.65)
                    .foregroundStyle(secondary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.leading, 5)
                    .accessibilityLabel(line.hasPrefix("•")
                        ? "Numéro de téléphone masqué, se terminant par \(suffix)" : line)
            } else {
                Spacer()
            }
        }
        .font(.system(size: compact ? 11 : 14, weight: .medium))
    }

    private func reading(_ meter: UsageMeter) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(meter.shortTitle)
                .font(.system(size: compact ? 12 : 14, weight: .medium))
                .foregroundStyle(secondary)
                .truncationMode(.middle)
            let used = Text(meter.usedGB.gigabytesText)
                .font(.system(size: compact ? 23 : 29, weight: .bold, design: .rounded))
            let total = Text(meter.limitGB.map { " / " + $0.gigabytesText } ?? " utilisés")
                .font(.system(size: compact ? 14 : 16, weight: .semibold, design: .rounded))
                .foregroundColor(secondary)
            Text("\(used)\(total)")
                .minimumScaleFactor(0.53)
                .accessibilityLabel("Consommation \(meter.usedGB.gigabytesText)\(meter.limitGB.map { " sur " + $0.gigabytesText } ?? "")")
            if compact, let limit = meter.limitGB, limit > 0 {
                gauge(meter, limit: limit).frame(height: 12).padding(.top, 4)
            } else if compact && snapshot.issue == nil {
                Label("Forfait à préciser", systemImage: "slider.horizontal.3")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(accent)
            }
        }
    }

    @ViewBuilder private var symbol: some View {
        if let meter = snapshot.meter, let limit = meter.limitGB, limit > 0 {
            let over = meter.usedGB > limit
            ZStack {
                gauge(meter, limit: limit)
                VStack(spacing: 1) {
                    Text(abs(limit - meter.usedGB).gigabytesText)
                        .font(.system(size: 21, weight: .bold, design: .rounded))
                        .minimumScaleFactor(0.5)
                    Text(over ? "de plus" : "restants")
                        .font(.system(size: 12, weight: .medium))
                }
                .foregroundStyle(over ? warning : accent)
                .padding(.horizontal, 19)
                Image(systemName: over ? "exclamationmark.triangle.fill" : "arrow.up.arrow.down")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(over ? warning : secondary)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .accessibilityHidden(true)
            }
        } else if snapshot.meter != nil && snapshot.issue == nil {
            VStack(spacing: 6) {
                Image(systemName: "slider.horizontal.3").font(.title2)
                Text("Forfait à préciser")
                    .font(.system(size: 13, weight: .semibold))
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
                    Image(systemName: actionIcon)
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

    private func gauge(_ meter: UsageMeter, limit: Double) -> some View {
        // SwiftUI masque le texte privé, mais il faut aussi masquer le niveau de la jauge.
        let progress = redaction.isEmpty ? min(max(meter.usedGB / limit, 0), 1) : 0
        let count = compact ? 27 : 36
        let filled = Int((Double(count) * progress).rounded())
        let color = meter.usedGB > limit ? warning : foreground
        return GeometryReader { geo in
            let width = geo.size.width
            let height = geo.size.height
            let step = width / CGFloat(count)
            ZStack {
                ForEach(0..<count, id: \.self) { i in
                    Capsule()
                        .fill(i < filled ? color : track)
                        .frame(width: compact ? step * 0.67 : width * 0.037,
                               height: compact ? height : height * 0.096)
                        .offset(x: compact ? (CGFloat(i) + 0.5) * step - width / 2 : 0,
                                y: compact ? 0 : -height * 0.451)
                        .rotationEffect(.degrees(compact ? 0 : -150 + 300 * Double(i) / Double(count - 1)))
                        .widgetAccentable(i < filled)
                }
            }
            .frame(width: width, height: height)
        }
        .accessibilityHidden(true)
    }

    private var status: some View {
        let notice = snapshot.issue?.shortTitle ?? (snapshot.isStale(at: date) ? "À actualiser" : nil)
        return VStack(alignment: .leading, spacing: 1) {
            if let notice {
                Label(notice, systemImage: "exclamationmark.triangle.fill")
                    .fontWeight(.semibold)
                    .foregroundStyle(warning)
            }
            if let stamp = snapshot.updatedAt {
                let sameDay = Calendar.current.isDate(stamp, inSameDayAs: date)
                let time = stamp.formatted(.dateTime.locale(Locale(identifier: "fr_FR")).hour().minute())
                let day = stamp.formatted(.dateTime.day(.twoDigits).month(.twoDigits).locale(Locale(identifier: "fr_FR")))
                Label(sameDay && notice == nil ? time : "\(day) \(time)", systemImage: "clock")
                    .monospacedDigit()
                    .accessibilityLabel(Text("Relevé du \(stamp.formatted(date: .abbreviated, time: .shortened))"))
            }
        }
        .font(.system(size: compact ? 11 : 12, weight: .medium))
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
        .font(.system(size: compact ? 13 : 15, weight: .semibold))
        .foregroundStyle(accent)
        .widgetAccentable()
    }
}
