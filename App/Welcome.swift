import SwiftUI

struct AppHeading: View {
    var demo = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 12) {
            Image("BrandMark")
                .resizable()
                .frame(width: 46, height: 46)
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text("YouPrice").font(.title2.bold())
                Text(demo ? "Démonstration" : "Suivi de ma consommation")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Palette.caption(scheme))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

enum WidgetPreviewFormat: CaseIterable {
    case small, medium, lockScreen

    var title: String {
        switch self {
        case .small: "Écran d’accueil, petit widget"
        case .medium: "Écran d’accueil, widget moyen"
        case .lockScreen: "Écran verrouillé, rond et rectangle"
        }
    }

    var symbol: String {
        switch self {
        case .small: "square"
        case .medium: "rectangle"
        case .lockScreen: "lock.fill"
        }
    }

    var next: Self {
        switch self {
        case .small: .medium
        case .medium: .lockScreen
        case .lockScreen: .small
        }
    }
}

struct PreviewGallery: View {
    private let snapshot: WidgetSnapshot?
    private let counter: WidgetCounter
    @Binding private var format: WidgetPreviewFormat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    init(snapshot: WidgetSnapshot? = nil, counter: WidgetCounter = .internet,
         format: Binding<WidgetPreviewFormat>) {
        self.snapshot = snapshot
        self.counter = counter
        _format = format
    }

    var body: some View {
        VStack(spacing: snapshot == nil ? 16 : 10) {
            ZStack {
                if snapshot == nil {
                    // Fondre les ondes dans la marge sans déborder sur la colonne voisine.
                    ZStack { waves }
                        .mask {
                            LinearGradient(colors: [.clear, .black, .black, .black, .black, .clear],
                                           startPoint: .leading, endPoint: .trailing)
                                .padding(.horizontal, -24)
                                .padding(.vertical, -48)
                        }
                }
                TimelineView(.periodic(from: .now, by: 60)) { context in
                    preview(at: context.date)
                }
            }
            .frame(maxWidth: .infinity, minHeight: snapshot == nil ? 208 : 164)
            .overlay {
                // Laisser VoiceOver lire les valeurs du widget et utiliser le sélecteur en dessous.
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { select(format.next) }
                    .accessibilityHidden(true)
            }

            HStack(spacing: 6) {
                Text(snapshot == nil ? "Exemples" : "Aperçu")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Palette.caption(scheme))
                Spacer(minLength: 0)
                HStack(spacing: 3) {
                    ForEach(WidgetPreviewFormat.allCases, id: \.self) { option in
                        formatButton(option)
                    }
                }
                .padding(.horizontal, 3)
                .background(Palette.surface(scheme), in: Capsule())
            }
        }
    }

    private var waves: some View {
        ForEach(0..<5) { index in
            let opacity = (0.55 - Double(index) * 0.09) * (scheme == .dark ? 0.35 : 1)
            Ellipse()
                .stroke(Palette.sky.opacity(opacity), lineWidth: 1.25)
                .frame(height: CGFloat(148 + 16 * index))
                .scaleEffect(x: 1 + CGFloat(index) * 0.085, y: 1)
                .rotationEffect(.degrees(-12))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder private func preview(at date: Date) -> some View {
        let compact = format == .small
        let example = snapshot == nil
        let data = snapshot ?? .example
        Group {
            if format == .lockScreen {
                LockScreenPreview(snapshot: data, date: date, counter: example ? nil : counter)
            } else {
                ConsoCard(snapshot: data, date: date, compact: compact,
                          counter: example && compact ? .all : counter)
                    .background(ConsoCard.background)
            }
        }
        .frame(maxWidth: compact ? 162 : (example ? 352 : .infinity))
        .frame(height: compact || example ? 162 : 164)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .contentShape(Rectangle())
        .shadow(color: Palette.blue.opacity(example ? 0.19 : 0), radius: 16, y: 10)
    }

    private func formatButton(_ option: WidgetPreviewFormat) -> some View {
        let selected = format == option
        return Button { select(option) } label: {
            HStack(spacing: 5) {
                Image(systemName: option.symbol)
                if option == .lockScreen { Text("Verrouillé") }
            }
            .font(.subheadline.bold())
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, option == .lockScreen ? 12 : 0)
            .frame(minWidth: 44, minHeight: 36)
            .foregroundStyle(selected ? Palette.midnight : Palette.tint(scheme))
            .background(selected ? Palette.blue : .clear, in: Capsule())
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(option.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func select(_ option: WidgetPreviewFormat) {
        withAnimation(reduceMotion ? nil : .snappy) { format = option }
    }
}

/// Les deux formats partagent le même relevé et les vues de l’extension WidgetKit.
private struct LockScreenPreview: View {
    let snapshot: WidgetSnapshot
    let date: Date
    let counter: WidgetCounter?

    var body: some View {
        GeometryReader { geo in
            let side = min(74, geo.size.width / 4.25)
            HStack(spacing: side * 0.42) {
                LockScreenCard(snapshot: snapshot, date: date, circular: true,
                               gaugeMode: counter == nil ? .remaining : .used, counter: counter ?? .internet)
                    .frame(width: side, height: side)
                    .accessibilityHidden(counter != nil)
                LockScreenCard(snapshot: snapshot, date: date, circular: false,
                               gaugeMode: .used, counter: counter ?? .all)
                    .frame(width: side * 2.35, height: side)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .background {
            ZStack {
                LinearGradient(colors: [Palette.link, Palette.deepBlue, Palette.midnight],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                Circle()
                    .fill(LinearGradient(colors: [Palette.sky.opacity(0.24), .clear],
                                         startPoint: .topLeading, endPoint: .bottom))
                    .scaleEffect(2.5)
                    .offset(x: 135, y: 80)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

struct AboutView: View {
    @ObservedObject var model: DashboardModel
    @State private var confirmReset = false
    @State private var hasLoginData = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

    private var canReset: Bool {
        model.state.issue != .locked && (model.state.issue != .signedOut || hasLoginData)
    }

    var body: some View {
        NavigationStack {
            List {
                VStack(alignment: .leading, spacing: 12) {
                    AppHeading()
                    Text("Application indépendante, sans affiliation avec YouPrice. Le suivi de l’opérateur fait référence.")
                        .font(.subheadline).foregroundStyle(Palette.caption(scheme))
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)

                Section("Mode d’emploi") {
                    DisclosureGroup("Écran d’accueil") {
                        Text("Connectez-vous sur YouPrice et choisissez votre ligne si plusieurs sont actives.")
                        Text("Sur l’écran d’accueil, maintenez le doigt sur une zone vide puis ouvrez la galerie de widgets. Recherchez « YouPrice Conso » et ajoutez le petit widget ou le moyen.")
                        Text("Maintenez le doigt sur le widget et choisissez « Modifier le widget ». Sélectionnez une ligne pour chaque exemplaire, ou « Ligne de l’app » pour suivre le choix par défaut.")
                    }
                    DisclosureGroup("Écran verrouillé") {
                        Text("Dans l’app, touchez « Verrouillé » sous l’aperçu pour comparer le rond et le rectangle. Ce choix ne modifie pas les widgets installés.")
                        Text("Maintenez le doigt sur l’écran verrouillé, puis touchez « Personnaliser » et choisissez l’écran verrouillé. Touchez la zone sous l’heure, puis « YouPrice Conso ».")
                        Text("Ajoutez le rond ou le rectangle. Touchez le widget ajouté pour choisir la ligne, la zone, le compteur et la jauge. Validez avec « OK ».")
                        Text("En mode « Tous les compteurs », le rond privilégie les consommations. Le rectangle affiche aussi les plafonds. Le numéro de téléphone reste masqué.")
                    }
                    DisclosureGroup("Compteurs et jauges") {
                        Text("Dans « Modifier le widget », touchez « Compteur » et choisissez Internet, SMS, Appels ou Tous les compteurs. Le choix dans l’app sert à prévisualiser chaque vue.")
                        Text("La vue d’ensemble affiche les trois consommations et leurs plafonds. Le symbole ∞ signifie illimité. Un tiret indique une valeur absente du relevé.")
                        Text("Pour un seul compteur, choisissez « Consommé » ou « Restant » dans « Jauge ». Si le plafond est inconnu ou illimité, le widget indique la consommation.")
                        Text("Dans « Zone », choisissez « France » ou « UE et DOM » pour les trois compteurs. « Zone de l’app » suit votre choix pour cette ligne.")
                        Text("L’UE et les DOM partagent une enveloppe Internet. Si YouPrice indique le plafond sans publier la consommation, le widget affiche le plafond seul.")
                        Text("Si le plafond Internet en France reste inconnu, renseignez « Forfait (Go) » dans les réglages du widget. Cette valeur ne vaut que pour ce widget et YouPrice reste prioritaire.")
                    }
                    DisclosureGroup("Mode démonstration") {
                        Text("Depuis l’accueil, touchez « Essayer sans compte ». Les deux lignes sont fictives. Les compteurs évoluent localement avec « Actualiser », sans contacter YouPrice.")
                        Text("Ajoutez vos widgets comme d’habitude. Touchez « Quitter » pour revenir à la connexion. Si vous avez choisi une ligne de démo dans un widget, remettez-le sur « Ligne de l’app ».")
                    }
                    DisclosureGroup("Actualisation") {
                        Text("L’heure affichée correspond à la dernière lecture du portail. YouPrice peut comptabiliser vos usages avec un décalage.")
                        Text("Le widget demande une mise à jour toutes les 30 minutes pendant la session. iOS décide du moment exact. Touchez le widget pour actualiser ou vous reconnecter.")
                    }
                    DisclosureGroup("Confidentialité") {
                        Text("Seuls l’espace client et l’API de YouPrice sont autorisés. L’app ne lit ni votre mot de passe ni votre code de confirmation.")
                        Text("YouPrice peut reconnaître cet iPhone grâce aux données du site conservées dans l’app. Un code peut toujours être demandé. Pour éviter de ressaisir vos identifiants, utilisez le remplissage automatique d’iOS.")
                        Text("Votre session, vos lignes et vos relevés sont conservés sur cet iPhone et partagés avec le widget. Touchez « Réinitialiser » pour les supprimer et vous déconnecter.")
                        Text("Les services externes sont bloqués. Certaines fonctions du site, comme la réinitialisation du mot de passe avec CAPTCHA, peuvent nécessiter le portail dans votre navigateur.")
                    }
                }
                .listRowBackground(Palette.surface(scheme))
            }
            .scrollContentBackground(.hidden)
            .task {
                if model.state.issue == .signedOut {
                    hasLoginData = await model.loginProfile.hasData()
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if canReset { resetButton }
            }
            .background(Palette.canvas(scheme))
            .navigationTitle("À propos")
            .toolbar { Button("Fermer") { dismiss() } }
        }
    }

    private var resetButton: some View {
        Button(role: .destructive) { confirmReset = true } label: {
            Label("Réinitialiser", systemImage: "trash")
                .font(.headline)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 18)
                .background(Palette.destructive, in: RoundedRectangle(cornerRadius: 19))
        }
        .buttonStyle(.plain)
        .disabled(model.busy)
        .accessibilityHint("Efface les données locales et vous déconnecte après confirmation.")
        .alert("Réinitialiser YouPrice Conso ?", isPresented: $confirmReset) {
            Button("Réinitialiser", role: .destructive) {
                guard canReset, !model.busy else { return }
                model.signOut()
                dismiss()
            }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Cette action vous déconnecte et efface les lignes, les relevés et les données de connexion de l’app. YouPrice pourra vous redemander un code. Votre forfait reste inchangé.")
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .background(Palette.canvas(scheme))
    }
}
