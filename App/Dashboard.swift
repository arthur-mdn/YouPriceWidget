import SwiftUI

struct Dashboard: View {
    @StateObject private var model = DashboardModel()
    @Environment(\.scenePhase) private var phase
    @Environment(\.colorScheme) private var scheme

    private var accent: Color { Palette.tint(scheme) }
    private var state: UsageState { model.state }

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                DashboardContent(model: model, size: geo.size)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(Palette.canvas(scheme).ignoresSafeArea())
        .task { model.activated() }
        .task(id: state.session?.expiresAt) { await model.checkExpiry() }
        .onChange(of: phase) { _, value in if value == .active { model.activated() } }
        .onOpenURL { model.open($0) }
        .sheet(item: $model.sheet) { sheet in
            switch sheet {
            case .login: PortalLogin(profile: model.loginProfile, onSession: model.connected)
            case .about: AboutView(model: model)
            case .widgetGuide:
                NavigationStack {
                    WidgetGuide(snapshot: model.snapshot, counter: model.preview, format: $model.format)
                        .navigationTitle("Ajouter un widget")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar { Button("Fermer") { model.sheet = nil } }
                }
                .presentationDragIndicator(.visible)
            case .lines: choices(lines: true)
            case .meters: choices(lines: false)
            }
        }
        .tint(accent)
    }

    private func choices(lines: Bool) -> some View {
        NavigationStack {
            List {
                if lines {
                    ForEach(state.lines, id: \.self) { line in
                        Button { model.choose(line: line) } label: {
                            HStack {
                                Text(UsageState.formattedLine(line)).monospacedDigit().privacySensitive()
                                Spacer()
                                if let alias = state.lineAlias(for: line) {
                                    Text(alias).font(.subheadline).foregroundStyle(Palette.caption(scheme))
                                }
                                if state.line == line { Image(systemName: "checkmark") }
                            }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .accessibilityAddTraits(state.line == line ? .isSelected : [])
                    }
                    .listRowBackground(Palette.surface(scheme))
                } else {
                    if !state.meters.contains(where: \.isDomestic) {
                        zoneRow(.france, title: "France", limit: nil)
                    }
                    ForEach(state.meters) { meter in
                        Button { model.choose(meter: meter) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(meter.zoneTitle).font(.headline)
                                    let used = DisplayVolume(meter.usedGB, limitGB: meter.limitGB)
                                    Text(used.text + (meter.limitGB.map { " / " + DisplayVolume($0).text } ?? ""))
                                        .font(.subheadline).foregroundStyle(Palette.caption(scheme))
                                }
                                Spacer()
                                if model.snapshot.meter?.id == meter.id { Image(systemName: "checkmark") }
                            }
                        }
                    }
                    .listRowBackground(Palette.surface(scheme))
                    if !state.meters.contains(where: \.isRoaming) {
                        zoneRow(.europeDOM, title: "UE et DOM", limit: state.record?.roaming?.limitGB)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Palette.canvas(scheme))
            .navigationTitle(lines ? "Quelle ligne ?" : "Quelle zone ?")
            .toolbar { Button("Fermer") { model.sheet = nil } }
        }
        .presentationDetents([.medium, .large])
    }

    private func zoneRow(_ zone: UsageZone, title: String, limit: Double?) -> some View {
        Button { model.choose(zone: zone) } label: {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.headline)
                    if let limit {
                        Text("Enveloppe de " + DisplayVolume(limit).text)
                            .font(.subheadline).foregroundStyle(Palette.caption(scheme))
                    }
                }
                Spacer()
                if (model.snapshot.roaming != nil) == (zone == .europeDOM) && model.snapshot.issue != .selectMeter {
                    Image(systemName: "checkmark")
                }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .listRowBackground(Palette.surface(scheme))
    }
}

struct DashboardContent: View {
    @ObservedObject var model: DashboardModel
    let size: CGSize
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize

    private var accent: Color { Palette.tint(scheme) }
    private var state: UsageState { model.state }

    var body: some View {
        let signedOut = state.issue == .signedOut
        let snapshot = model.snapshot
        let landscape = size.height < 500 && size.width > size.height
        let margin: CGFloat = landscape || size.width < 375 ? 16 : 24
        let gap: CGFloat = landscape ? 16 : 32
        let columnWidth = (size.width - 2 * margin - gap) / 2
        let wide = columnWidth >= 272 && !typeSize.isAccessibilitySize && (signedOut || snapshot.hasReadings)
        let short = size.height < 700 || (signedOut && size.height < 790)
        VStack(alignment: .leading, spacing: short ? 10 : 22) {
            HStack(spacing: 4) {
                AppHeading(demo: state.isDemo)
                Spacer(minLength: 0)
                if state.isDemo {
                    Button("Quitter", action: model.leaveDemo)
                        .font(.subheadline.bold())
                        .accessibilityLabel("Quitter la démonstration")
                        .padding(.horizontal, 12)
                        .frame(minHeight: 44)
                        .background(accent.opacity(0.10), in: Capsule())
                        .disabled(model.busy)
                }
                if state.canBrowse && state.line != nil && snapshot.issue == nil {
                    Button(action: model.action) {
                        Group {
                            if model.busy {
                                ProgressView()
                            } else {
                                Image(systemName: "arrow.clockwise")
                                    .font(.title3.weight(.semibold))
                            }
                        }
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                        .foregroundStyle(accent)
                    }
                    .disabled(model.busy)
                    .accessibilityLabel(model.busy ? "Actualisation en cours" : "Actualiser")
                }
                Button { model.sheet = .about } label: {
                    Image(systemName: "info.circle")
                        .font(.title2.weight(.medium)).frame(width: 44, height: 44)
                        .foregroundStyle(accent)
                }
                .accessibilityLabel("À propos")
            }
            .padding(.trailing, -8)
            if wide {
                HStack(spacing: gap) {
                    if signedOut {
                        VStack(alignment: .leading, spacing: landscape ? 16 : 28) {
                            introduction
                            signIn
                        }
                        .frame(maxWidth: .infinity)
                        PreviewGallery(format: $model.format)
                    } else {
                        preview(snapshot)
                        VStack(alignment: .leading, spacing: 18) {
                            details(snapshot, wide: true)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .frame(maxHeight: .infinity)
            } else if signedOut {
                VStack(alignment: .leading, spacing: 0) {
                    Spacer(minLength: 0)
                    introduction
                    Spacer(minLength: 10)
                    PreviewGallery(format: $model.format)
                    Spacer(minLength: 10)
                    signIn
                }
            } else {
                if snapshot.hasReadings { preview(snapshot) }
                details(snapshot, wide: false)
            }
        }
        .padding(.horizontal, margin)
        .padding(.top, short ? 8 : 14)
        .padding(.bottom, short ? 12 : 24)
        .frame(minHeight: size.height, alignment: .top)
        .frame(maxWidth: wide ? 920 : 520)
        .frame(maxWidth: .infinity)
        .fontDesign(.rounded)
        .foregroundStyle(scheme == .dark ? Color.white : Palette.ink)
    }

    private var introduction: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Votre forfait,")
                Text("en un coup d’œil.").foregroundStyle(accent)
            }
            .font(.system(size.height < 700 ? .title : .largeTitle, design: .rounded, weight: .bold))
            .accessibilityElement(children: .combine)
            Text("Suivez Internet, vos SMS et vos appels sur l’écran d’accueil ou l’écran verrouillé.")
                .foregroundStyle(Palette.caption(scheme))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var signIn: some View {
        VStack(spacing: 6) {
            primaryButton("Se connecter à YouPrice", icon: "arrow.up.right")
            Button(action: model.startDemo) {
                Label("Essayer sans compte", systemImage: "play.circle")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .disabled(model.busy)
            .accessibilityHint("Deux lignes fictives, sans connexion à YouPrice.")
            Label("Connexion directe · Session sur cet iPhone", systemImage: "lock.shield")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .accessibilityLabel("Connexion directe à YouPrice. Votre session reste sur cet iPhone.")
        }
    }

    private func preview(_ snapshot: WidgetSnapshot) -> some View {
        VStack(spacing: 12) {
            Picker("Aperçu du compteur", selection: $model.preview) {
                ForEach([WidgetCounter.all, .internet, .sms, .calls], id: \.self) { counter in
                    Text(counter.title).tag(counter)
                }
            }
            .pickerStyle(.segmented)
            PreviewGallery(snapshot: snapshot, counter: model.preview, format: $model.format)
        }
    }

    private func dateRow(_ title: String, _ value: String) -> some View {
        let label = Text(title).fontWeight(.semibold)
        let detail = Text(value).foregroundStyle(Palette.caption(scheme))
        return ViewThatFits(in: .horizontal) {
            HStack {
                label
                Spacer(minLength: 8)
                detail
            }
            VStack(alignment: .leading, spacing: 2) {
                label
                detail
            }
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func details(_ snapshot: WidgetSnapshot, wide: Bool) -> some View {
        if state.issue == .selectLine {
            VStack(alignment: .leading, spacing: 6) {
                Text("Quelle ligne suivre ?").font(.title2.bold())
                Text("Vous pourrez choisir une autre ligne pour chaque widget.")
                    .foregroundStyle(Palette.caption(scheme))
            }
            .fixedSize(horizontal: false, vertical: true)
        } else if let issue = snapshot.issue {
            VStack(alignment: .leading, spacing: 6) {
                Label(issue.shortTitle, systemImage: issue.needsLogin ? "lock" : "info.circle")
                    .font(.headline)
                Text(issue.explanation).font(.subheadline).foregroundStyle(Palette.caption(scheme))
            }.fixedSize(horizontal: false, vertical: true)
        }
        if state.canBrowse && !state.lines.isEmpty && state.issue != .lineUnavailable {
            VStack(spacing: 0) {
                if state.displayedID != nil || (model.widgetZone != .app && state.line != nil) {
                    HStack {
                        Label("Vue du widget", systemImage: "rectangle.on.rectangle")
                        Spacer()
                        Button("Retour à l’app") { model.showDefaultLine() }
                    }
                    .font(.subheadline.bold()).padding(.vertical, 16)
                } else {
                    selectionRow("Ligne par défaut", value: state.line.map(state.label) ?? "Choisir", icon: "simcard", sheet: .lines)
                }
                if state.updatedAt != nil || !state.meters.isEmpty {
                    Divider().overlay(Palette.caption(scheme).opacity(0.22))
                    let label = snapshot.roaming != nil ? "UE et DOM" : (snapshot.issue == .selectMeter ? "Choisir" : "France")
                    selectionRow("Zone", value: snapshot.meter?.zoneTitle ?? label, icon: "globe.europe.africa", sheet: .meters)
                }
            }
            .padding(.horizontal, 16)
            .background(Palette.surface(scheme), in: RoundedRectangle(cornerRadius: 20))
            .disabled(model.busy)
        }
        if snapshot.roaming != nil && snapshot.updatedAt != nil {
            Label("L’UE et les DOM partagent une enveloppe incluse dans le forfait. Un tiret indique une valeur que YouPrice ne précise pas.", systemImage: "info.circle")
                .font(.footnote).foregroundStyle(Palette.caption(scheme))
                .fixedSize(horizontal: false, vertical: true)
        } else if model.preview.includesInternet, let meter = snapshot.meter, meter.limitGB == nil {
            Label("Plafond non précisé par YouPrice. Pour afficher la jauge, maintenez le doigt sur le widget, choisissez « Modifier le widget » et renseignez « Forfait (Go) ».", systemImage: "gauge.with.dots.needle.50percent")
                .font(.footnote).foregroundStyle(Palette.caption(scheme))
                .fixedSize(horizontal: false, vertical: true)
        }
        if let date = state.updatedAt {
            TimelineView(.periodic(from: .now, by: 60)) { context in
                let french = Locale(identifier: "fr_FR")
                VStack(alignment: .leading, spacing: 5) {
                    if let reset = WidgetSnapshot.nextQuotaReset(after: context.date) {
                        let calendar = WidgetSnapshot.billingCalendar
                        let month = reset.formatted(Date.FormatStyle(locale: french, calendar: calendar, timeZone: calendar.timeZone).month(.wide))
                        dateRow("Remise à zéro prévue", "1er \(month)")
                    }
                    dateRow(state.isDemo ? "Dernier relevé fictif" : "Dernier relevé",
                            date.formatted(.dateTime.locale(french).day().month(.abbreviated).year().hour().minute()))
                }
            }
        }
        if !wide && size.height >= 640 { Spacer(minLength: 8) }
        if state.issue == .lineUnavailable {
            primaryButton("Revenir à la ligne par défaut", icon: "arrow.uturn.left")
        } else if state.issue != .selectLine {
            if let issue = snapshot.issue {
                primaryButton(issue.actionLabel, icon: issue.needsLogin ? "lock.open" : "arrow.clockwise")
            } else if state.canBrowse, state.line != nil {
                primaryButton("Ajouter un widget", icon: "plus") {
                    model.sheet = .widgetGuide
                }
                .accessibilityHint("Afficher les étapes pour ajouter le widget dans iOS.")
            }
        }
    }

    private func primaryButton(_ title: String, icon: String, action: (() -> Void)? = nil) -> some View {
        let loading = action == nil && model.busy
        return Button(action: action ?? model.action) {
            HStack(spacing: 10) {
                if loading { ProgressView().tint(Palette.midnight) }
                Text(loading ? "Actualisation…" : title)
                Spacer(minLength: 0)
                if !loading { Image(systemName: icon) }
            }
            .font(.headline).padding(.horizontal, 21).padding(.vertical, 19)
            .frame(maxWidth: .infinity)
            .foregroundStyle(Palette.midnight)
            .background(Palette.blue, in: RoundedRectangle(cornerRadius: 19))
        }
        .buttonStyle(.plain)
        .disabled(loading)
    }

    private func selectionRow(_ title: String, value: String, icon: String,
                              sheet: DashboardModel.Sheet) -> some View {
        Button { model.sheet = sheet } label: {
            HStack(spacing: 12) {
                Image(systemName: icon).frame(width: 24).foregroundStyle(accent)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.subheadline.weight(.medium)).foregroundStyle(Palette.caption(scheme))
                    Text(value).font(.headline)
                }
                Spacer()
                if model.busy && state.issue == .selectLine {
                    ProgressView().accessibilityLabel("Chargement de la ligne")
                } else {
                    Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(accent)
                }
            }.padding(.vertical, size.height < 640 ? 10 : 14).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private extension UsageMeter {
    var zoneTitle: String {
        switch selectorTitle {
        case "En France": "France"
        case "Europe et DOM": "UE et DOM"
        default: selectorTitle
        }
    }
}
