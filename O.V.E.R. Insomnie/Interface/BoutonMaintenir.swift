import Foundation
import SwiftUI

/// Le petit rond « maintenir pour arrêter », à droite du compte à rebours.
///
/// Un anneau doré se dessine pendant `Mouvements.dureeMaintien` tant que le
/// bouton est enfoncé ; seul un anneau complet arrête la session. Relâcher
/// trop tôt ou glisser ailleurs le fait revenir sans rien faire : un clic
/// perdu vers l'horloge ne peut pas couper une session.
struct BoutonMaintenir: View {
    let reduire: Bool
    let action: () -> Void

    @State private var progression: CGFloat = 0
    @State private var enfonce = false
    /// Un appui est en cours (même annulé en glissant) : un même geste ne relance jamais le maintien.
    @State private var appuiEnCours = false
    @State private var tacheMaintien: Task<Void, Never>?

    private let diametre: CGFloat = 18
    private let epaisseur: CGFloat = 1.6
    /// Au-delà de cette distance, le maintien est annulé.
    private let distanceAnnulation: CGFloat = 12

    var body: some View {
        ZStack {
            Circle().stroke(.primary.opacity(0.2), lineWidth: epaisseur)
            Circle()
                .trim(from: 0, to: progression)
                .stroke(Palette.or, style: StrokeStyle(lineWidth: epaisseur, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Image(systemName: "xmark")
                .font(.system(size: 7, weight: .bold))
                .foregroundStyle(.primary.opacity(0.85))
        }
        .frame(width: diametre, height: diametre)
        .scaleEffect(enfonce && !reduire ? 1.12 : 1)
        .animation(Mouvements.vif(reduire: reduire), value: enfonce)
        .frame(width: 20, height: 20)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { valeur in
                    if !appuiEnCours {
                        appuiEnCours = true
                        commencer()
                    } else if enfonce, hypot(valeur.translation.width, valeur.translation.height) > distanceAnnulation {
                        relacher()
                    }
                }
                .onEnded { _ in
                    appuiEnCours = false
                    if enfonce { relacher() }
                }
        )
        .help("Maintenir pour arrêter la session")
        .accessibilityLabel("Arrêter la session")
        .accessibilityHint("Maintenir appuyé")
        .accessibilityAction { action() }
    }

    private func commencer() {
        enfonce = true
        let duree = Mouvements.dureeMaintien
        withAnimation(.linear(duration: duree)) { progression = 1 }
        tacheMaintien?.cancel()
        tacheMaintien = Task { @MainActor in
            try? await Task.sleep(for: .seconds(duree))
            guard !Task.isCancelled, enfonce else { return }
            declencher()
        }
    }

    /// Relâché ou glissé avant la fin de l'anneau : rien ne se passe.
    private func relacher() {
        tacheMaintien?.cancel()
        tacheMaintien = nil
        enfonce = false
        withAnimation(Mouvements.vif(reduire: reduire)) { progression = 0 }
    }

    private func declencher() {
        tacheMaintien = nil
        enfonce = false
        action()
        withAnimation(Mouvements.vif(reduire: reduire)) { progression = 0 }
    }
}
