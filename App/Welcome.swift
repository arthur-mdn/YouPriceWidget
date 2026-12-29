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
                    Ellipse()
                        .stroke(Palette.sky.opacity(0.55 - Double(index) * 0.09), lineWidth: 1.25)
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
                .background(scheme == .dark ? Palette.ink : Palette.mist, in: Capsule())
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

struct HelpView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        NavigationStack {
            List {
                Section("Installer le widget") {
                    Label("Connectez-vous sur YouPrice et choisissez votre ligne si plusieurs sont actives.", systemImage: "1.circle")
                    Label("Sur l’écran d’accueil, maintenez le doigt sur une zone vide, puis ouvrez la galerie de widgets.", systemImage: "2.circle")
                    Label("Recherchez « Ma conso » et ajoutez le petit widget ou le moyen.", systemImage: "3.circle")
                    Label("Maintenez le doigt sur le widget et choisissez « Modifier le widget ». Sélectionnez une ligne pour chaque exemplaire, ou « Ligne de l’app » pour suivre le choix par défaut.", systemImage: "4.circle")
                }
                Section("Jauge de consommation") {
                    Text("Si le suivi ne précise pas le plafond, Ma conso consulte le détail du forfait YouPrice pour les données en France. Si la limite reste inconnue, saisissez le volume inclus dans « Forfait (Go) » en modifiant le widget.")
                    Text("Cette valeur facultative concerne uniquement ce widget. Vérifiez-la en cas de changement de ligne ou de compteur. Le plafond fourni par YouPrice reste prioritaire.")
                }
                Section("Actualisation") {
                    Text("L’heure affichée correspond à la dernière lecture du portail. YouPrice peut comptabiliser vos usages avec un décalage.")
                    Text("Le widget demande une mise à jour toutes les 30 minutes pendant la session. iOS décide du moment exact. Touchez le widget pour actualiser ou vous reconnecter.")
                }
                Section("Confidentialité") {
                    Text("Seuls l’espace client et l’API de YouPrice sont autorisés. L’app ne lit ni votre mot de passe ni votre code de confirmation.")
                    Text("Le jeton de session, les lignes et leurs relevés restent dans le trousseau de cet iPhone, partagé avec le widget. Déconnectez-vous dans l’app pour les supprimer.")
                    Text("Les services externes sont bloqués. Certaines fonctions du site, comme la réinitialisation du mot de passe avec CAPTCHA, peuvent nécessiter le portail dans votre navigateur.")
                }
                Section {
                    Text("Application indépendante, sans affiliation avec YouPrice. Le suivi fourni par l’opérateur fait référence.")
                        .font(.footnote).foregroundStyle(Palette.caption(scheme))
                }
            }
            .scrollContentBackground(.hidden)
            .background(Palette.canvas(scheme))
            .navigationTitle("Mode d’emploi")
            .toolbar { Button("Fermer") { dismiss() } }
        }
    }
}
