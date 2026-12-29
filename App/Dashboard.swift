import SwiftUI

struct Dashboard: View {
    @StateObject private var model = DashboardModel()
    @Environment(\.scenePhase) private var phase
    @Environment(\.colorScheme) private var scheme
    @State private var confirmReset = false

    private var accent: Color { Palette.tint(scheme) }
    private var foreground: Color { scheme == .dark ? .white : Palette.ink }
    private var state: UsageState { model.state }

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    HStack(spacing: 10) {
                        SignalMark().frame(width: 38, height: 38)
                        Text("Ma conso").font(.title2.bold())
                        Spacer()
                        Button { model.sheet = .help } label: {
                            Image(systemName: "questionmark.circle")
                                .font(.title2.weight(.medium)).frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("Aide et confidentialité")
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
            case .login: PortalLogin(onSession: model.connected)
            case .help: HelpView()
            case .lines: choices(lines: true)
            case .meters: choices(lines: false)
            }
        }
        .tint(accent)
        .confirmationDialog("Se déconnecter de Ma conso ?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Effacer et se déconnecter", role: .destructive) { model.signOut() }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Cet iPhone oubliera la session, les lignes et le dernier relevé. Votre forfait reste inchangé.")
        }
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
                Text("Suivez vos données mobiles YouPrice directement sur l’écran d’accueil.")
                    .foregroundStyle(Palette.caption(scheme))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            PreviewGallery()
            Spacer(minLength: 0)
            VStack(spacing: 15) {
                primaryButton("Se connecter à YouPrice", icon: "arrow.up.right")
                Label {
                    Text("Session dans le trousseau de cet iPhone.\nConnexion directe à YouPrice.")
                        .fixedSize(horizontal: false, vertical: true)
                } icon: { Image(systemName: "lock.shield") }
                    .font(.footnote.weight(.medium)).foregroundStyle(Palette.caption(scheme))
            }
        }
    }

    private var connected: some View {
        Group {
            if state.selectedMeter != nil {
                TimelineView(.periodic(from: .now, by: 60)) { context in
                    ConsoCard(snapshot: state.snapshot, date: context.date, compact: false)
                        .frame(height: 164)
                        .background(ConsoCard.background)
                        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                }
            }
            if let issue = state.issue {
                VStack(alignment: .leading, spacing: 6) {
                    Label(issue.shortTitle, systemImage: issue.needsLogin ? "lock" : "info.circle")
                        .font(.headline)
                    Text(issue.explanation).font(.subheadline).foregroundStyle(Palette.caption(scheme))
                }.fixedSize(horizontal: false, vertical: true)
            }
            if state.session != nil && !state.lines.isEmpty && state.issue != .lineUnavailable {
                VStack(spacing: 0) {
                    if state.displayedID != nil {
                        HStack {
                            Label("Ligne du widget", systemImage: "simcard")
                            Spacer()
                            Button("Retour à l’app") { model.showDefaultLine() }
                        }
                        .font(.subheadline.bold()).padding(.vertical, 16)
                    } else {
                        selectionRow("Ligne par défaut", value: state.line.map(state.label) ?? "Choisir", icon: "simcard", sheet: .lines)
                    }
                    if !state.meters.isEmpty {
                        Divider()
                        selectionRow("Compteur", value: state.selectedMeter?.title ?? "Choisir",
                                     icon: "chart.bar", sheet: .meters)
                    }
                }
                .padding(.horizontal, 16)
                .background(scheme == .dark ? Palette.ink : Palette.mist.opacity(0.55),
                            in: RoundedRectangle(cornerRadius: 20))
                .disabled(model.busy)
            }
            if let meter = state.selectedMeter, meter.limitGB == nil {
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
            VStack(spacing: 12) {
                if state.issue == .lineUnavailable {
                    primaryButton("Revenir à la ligne par défaut", icon: "arrow.uturn.left")
                } else {
                    primaryButton(state.issue?.actionLabel ?? "Actualiser", icon: state.issue?.needsLogin == true ? "lock.open" : "arrow.clockwise")
                }
                if model.canReset {
                    Button("Effacer mes données et me déconnecter", role: .destructive) { confirmReset = true }
                        .font(.footnote.weight(.medium)).frame(minHeight: 44)
                        .disabled(model.busy)
                }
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
                    Text(title).font(.caption).foregroundStyle(Palette.caption(scheme))
                    Text(value).font(.headline)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.tertiary)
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
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(line).monospacedDigit().privacySensitive()
                                    Text("Widget · \(state.label(for: line))").font(.caption).foregroundStyle(Palette.caption(scheme))
                                }
                                Spacer()
                                if state.line == line { Image(systemName: "checkmark") }
                            }
                        }
                    }
                } else {
                    ForEach(state.meters) { meter in
                        Button { model.choose(meter: meter) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(meter.title).font(.headline)
                                    Text(meter.usedGB.gigabytesText + (meter.limitGB.map { " / " + $0.gigabytesText } ?? ""))
                                        .font(.subheadline).foregroundStyle(Palette.caption(scheme))
                                }
                                Spacer()
                                if state.meterID == meter.id { Image(systemName: "checkmark") }
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Palette.canvas(scheme))
            .navigationTitle(lines ? "Quelle ligne ?" : "Quel compteur ?")
            .toolbar { Button("Fermer") { model.sheet = nil } }
        }
        .presentationDetents([.medium, .large])
    }
}
