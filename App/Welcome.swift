import SwiftUI

struct SignalMark: View {
    private let bars = [Palette.sky, Palette.mist, .white, Palette.ink]

    var body: some View {
        GeometryReader { geo in
            let side = geo.size.width
            HStack(alignment: .bottom, spacing: side * 0.045) {
                ForEach(bars.indices, id: \.self) { i in
                    Capsule()
                        .fill(bars[i])
                        .frame(width: side * 0.104, height: side * (0.18 + CGFloat(i) * 0.125))
                }
            }
            .frame(width: side, height: side)
            .background(Palette.blue)
            .clipShape(RoundedRectangle(cornerRadius: side * 0.29, style: .continuous))
        }
        .accessibilityHidden(true)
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
                ConsoCard(snapshot: .example, date: .now, compact: compact)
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
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        NavigationStack {
            List {
                HStack(spacing: 16) {
                    SignalMark().frame(width: 56, height: 56)
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Ma conso").font(.title3.bold())
                        Text("Application indépendante, sans affiliation avec YouPrice. Le suivi de l’opérateur fait référence.")
                            .font(.subheadline).foregroundStyle(Palette.caption(scheme))
                    }
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)

                Section("Mode d’emploi") {
                    DisclosureGroup("Installer le widget") {
                        Text("Connectez-vous sur YouPrice et choisissez votre ligne si plusieurs sont actives.")
                        Text("Sur l’écran d’accueil, maintenez le doigt sur une zone vide puis ouvrez la galerie de widgets. Recherchez « Ma conso » et ajoutez le petit widget ou le moyen.")
                        Text("Maintenez le doigt sur le widget et choisissez « Modifier le widget ». Sélectionnez une ligne pour chaque exemplaire, ou « Ligne de l’app » pour suivre le choix par défaut.")
                    }
                    DisclosureGroup("Jauge de consommation") {
                        Text("Maintenez le doigt sur le widget, choisissez « Modifier le widget », puis « Jauge ». Sélectionnez « Volume consommé » ou « Volume restant » pour chaque widget. La barre du petit format et l’anneau du format moyen suivent ce choix.")
                        Text("Si le suivi ne précise pas le plafond, Ma conso consulte le détail du forfait YouPrice pour les données en France. Si la limite reste inconnue, saisissez le volume inclus dans « Forfait (Go) » en modifiant le widget.")
                        Text("Cette valeur facultative concerne uniquement ce widget. Vérifiez-la en cas de changement de ligne ou de compteur. Le plafond fourni par YouPrice reste prioritaire.")
                    }
                    DisclosureGroup("Actualisation") {
                        Text("L’heure affichée correspond à la dernière lecture du portail. YouPrice peut comptabiliser vos usages avec un décalage.")
                        Text("Le widget demande une mise à jour toutes les 30 minutes pendant la session. iOS décide du moment exact. Touchez le widget pour actualiser ou vous reconnecter.")
                    }
                    DisclosureGroup("Confidentialité") {
                        Text("Seuls l’espace client et l’API de YouPrice sont autorisés. L’app ne lit ni votre mot de passe ni votre code de confirmation.")
                        Text("Votre session, vos lignes et vos relevés sont conservés sur cet iPhone et partagés avec le widget. Touchez « Réinitialiser » pour les supprimer et vous déconnecter.")
                        Text("Les services externes sont bloqués. Certaines fonctions du site, comme la réinitialisation du mot de passe avec CAPTCHA, peuvent nécessiter le portail dans votre navigateur.")
                    }
                }
                .listRowBackground(Palette.surface(scheme))
            }
            .scrollContentBackground(.hidden)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if model.canReset { resetButton }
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
        .alert("Réinitialiser Ma conso ?", isPresented: $confirmReset) {
            Button("Réinitialiser", role: .destructive) {
                guard model.canReset, !model.busy else { return }
                model.signOut()
                dismiss()
            }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Cette action vous déconnecte et efface les lignes et leurs relevés de cet iPhone. Votre forfait reste inchangé.")
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .background(Palette.canvas(scheme))
    }
}
