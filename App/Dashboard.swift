import SwiftUI

struct Dashboard: View {
    @StateObject private var model = DashboardModel()
    @Environment(\.scenePhase) private var phase
    @Environment(\.colorScheme) private var scheme

    private var accent: Color { Palette.tint(scheme) }
    private var foreground: Color { scheme == .dark ? .white : Palette.ink }
    private var state: UsageState { model.state }

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    HStack(spacing: 10) {
                        AppHeading()
                        Spacer()
                        Button { model.sheet = .about } label: {
                            Image(systemName: "info.circle")
                                .font(.title2.weight(.medium)).frame(width: 44, height: 44)
                                .foregroundStyle(accent)
                        }
                        .accessibilityLabel("À propos")
                    }
                    .padding(.trailing, -8)
                    if state.issue == .signedOut {
                        welcome
                    } else {
                        connected
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 14)
                .padding(.bottom, 24)
                .frame(minHeight: geo.size.height, alignment: .top)
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(Palette.canvas(scheme).ignoresSafeArea())
        .fontDesign(.rounded)
        .foregroundStyle(foreground)
        .task { model.activated() }
        .task(id: state.session?.expiresAt) { await model.checkExpiry() }
        .onChange(of: phase) { _, value in if value == .active { model.activated() } }
        .onOpenURL { model.open($0) }
        .sheet(item: $model.sheet) { sheet in
            switch sheet {
            case .login: PortalLogin(profile: model.loginProfile, onSession: model.connected)
            case .about: AboutView(model: model)
            case .lines: choices(lines: true)
            case .meters: choices(lines: false)
            }
        }
        .tint(accent)
    }

    private var welcome: some View {
        Group {
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Votre forfait,")
                    Text("en un coup d’œil.").foregroundStyle(accent)
                }
                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                .accessibilityElement(children: .combine)
                Text("Suivez votre consommation Internet, vos SMS et vos appels sur l’écran d’accueil.")
                    .foregroundStyle(Palette.caption(scheme))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            PreviewGallery()
            Spacer(minLength: 0)
            VStack(spacing: 15) {
                primaryButton("Se connecter à YouPrice", icon: "arrow.up.right")
                Label {
                    Text("Connexion directe à YouPrice.\nVotre session reste sur cet iPhone.")
                        .fixedSize(horizontal: false, vertical: true)
                } icon: { Image(systemName: "lock.shield") }
                    .font(.footnote.weight(.medium)).foregroundStyle(Palette.caption(scheme))
            }
        }
    }

    private var connected: some View {
        Group {
            let snapshot = model.snapshot
            if snapshot.hasReadings {
                VStack(spacing: 12) {
                    Picker("Aperçu du compteur", selection: $model.preview) {
                        ForEach([WidgetCounter.all, .internet, .sms, .calls], id: \.self) { counter in
                            Text(counter.title).tag(counter)
                        }
                    }
                    .pickerStyle(.segmented)
                    TimelineView(.periodic(from: .now, by: 60)) { context in
                        ConsoCard(snapshot: snapshot, date: context.date, compact: false, counter: model.preview)
                            .frame(height: 164)
                            .background(ConsoCard.background)
                            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                    }
                }
            }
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
            if state.session != nil && !state.lines.isEmpty && state.issue != .lineUnavailable {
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
                VStack(alignment: .leading, spacing: 5) {
                    Text("Dernier relevé").font(.subheadline.bold())
                    Text(date.formatted(.dateTime.locale(Locale(identifier: "fr_FR")).day().month(.wide).year().hour().minute()))
                        .foregroundStyle(Palette.caption(scheme)).font(.subheadline)
                }
            }
            Spacer(minLength: 8)
            if state.issue == .lineUnavailable {
                primaryButton("Revenir à la ligne par défaut", icon: "arrow.uturn.left")
            } else if state.issue != .selectLine {
                primaryButton(snapshot.issue?.actionLabel ?? "Actualiser", icon: snapshot.issue?.needsLogin == true ? "lock.open" : "arrow.clockwise")
            }
        }
    }

    private func primaryButton(_ title: String, icon: String) -> some View {
        Button(action: model.action) {
            HStack(spacing: 10) {
                if model.busy { ProgressView().tint(Palette.midnight) }
                Text(model.busy ? "Actualisation…" : title)
                Spacer(minLength: 0)
                if !model.busy { Image(systemName: icon) }
            }
            .font(.headline).padding(.horizontal, 21).padding(.vertical, 19)
            .frame(maxWidth: .infinity)
            .foregroundStyle(Palette.midnight)
            .background(Palette.blue, in: RoundedRectangle(cornerRadius: 19))
        }
        .buttonStyle(.plain)
        .disabled(model.busy)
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
            }.padding(.vertical, 14).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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

private extension UsageMeter {
    var zoneTitle: String {
        switch selectorTitle {
        case "En France": "France"
        case "Europe et DOM": "UE et DOM"
        default: selectorTitle
        }
    }
}
