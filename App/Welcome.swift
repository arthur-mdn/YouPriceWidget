import SwiftUI

struct AppHeading: View {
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
                Text("Suivi de ma consommation")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Palette.caption(scheme))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

struct PreviewGallery: View {
    @State private var compact = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: 16) {
            ZStack {
                ForEach(0..<5) { index in
                    let opacity = (0.55 - Double(index) * 0.09) * (scheme == .dark ? 0.35 : 1)
                    Ellipse()
                        .stroke(Palette.sky.opacity(opacity), lineWidth: 1.25)
                        .frame(height: CGFloat(148 + 16 * index))
                        .scaleEffect(x: 1 + CGFloat(index) * 0.085, y: 1)
                        .rotationEffect(.degrees(-12))
                }
                ConsoCard(snapshot: .example, date: .now, compact: compact, counter: compact ? .all : .internet)
                    .frame(maxWidth: compact ? 162 : 352)
                    .frame(height: 162)
                    .background(ConsoCard.background)
                    .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                    .shadow(color: Palette.blue.opacity(0.19), radius: 16, y: 10)
                    .allowsHitTesting(false)
            }
            .frame(maxWidth: .infinity, minHeight: 208)
            .contentShape(Rectangle())
            .onTapGesture { toggle() }
            .accessibilityLabel("Exemple du widget")
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("Changer la taille de l’exemple")
            HStack {
                Text("Exemple de widget").font(.footnote.weight(.semibold)).foregroundStyle(Palette.caption(scheme))
                Spacer()
                HStack(spacing: 3) {
                    sizeButton(small: true)
                    sizeButton(small: false)
                }
                .padding(3)
                .background(Palette.surface(scheme), in: Capsule())
            }
        }
    }

    private func sizeButton(small: Bool) -> some View {
        Button {
            if small != compact { toggle() }
        } label: {
            Image(systemName: small ? "square" : "rectangle")
                .font(.subheadline.bold()).frame(width: 45, height: 30)
                .foregroundStyle(compact == small ? Palette.midnight : Palette.tint(scheme))
                .background(compact == small ? Palette.blue : .clear, in: Capsule())
        }
        .accessibilityLabel(small ? "Petit widget" : "Widget moyen")
        .accessibilityAddTraits(compact == small ? .isSelected : [])
    }

    private func toggle() {
        withAnimation(reduceMotion ? nil : .snappy) { compact.toggle() }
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
                    DisclosureGroup("Installer le widget") {
                        Text("Connectez-vous sur YouPrice et choisissez votre ligne si plusieurs sont actives.")
                        Text("Sur l’écran d’accueil, maintenez le doigt sur une zone vide puis ouvrez la galerie de widgets. Recherchez « YouPrice Conso » et ajoutez le petit widget ou le moyen.")
                        Text("Maintenez le doigt sur le widget et choisissez « Modifier le widget ». Sélectionnez une ligne pour chaque exemplaire, ou « Ligne de l’app » pour suivre le choix par défaut.")
                    }
                    DisclosureGroup("Compteurs et jauges") {
                        Text("Dans « Modifier le widget », touchez « Compteur » et choisissez Internet, SMS, Appels ou Tous les compteurs. Le choix dans l’app sert à prévisualiser chaque vue.")
                        Text("La vue d’ensemble affiche les trois consommations et leurs plafonds. Le symbole ∞ signifie illimité. Un tiret indique une valeur absente du relevé.")
                        Text("Pour un seul compteur, choisissez « Consommé » ou « Restant » dans « Jauge ». Si le plafond est inconnu ou illimité, le widget indique la consommation.")
                        Text("La zone choisie dans l’app concerne Internet. Pour les SMS et les appels, l’app privilégie les totaux en France. Si le relevé ne précise pas les plafonds, l’app vérifie les services inclus en France dans votre forfait.")
                        Text("Si le suivi ne précise pas le plafond, l’app consulte le détail du forfait YouPrice pour les données en France. Si la limite reste inconnue, saisissez le volume inclus dans « Forfait (Go) » en modifiant le widget.")
                        Text("Cette valeur facultative concerne uniquement ce widget. Vérifiez-la en cas de changement de ligne ou de compteur. Le plafond fourni par YouPrice reste prioritaire.")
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
