import Foundation
import SwiftUI

/// Le bouton ✓ à droite des pastilles : le même effet qu'Entrée.
///
/// Doré plein quand une durée est tapée ; sinon un simple contour doré
/// (en démarrage, il lance alors la durée par défaut, comme Entrée ; en
/// prolongation, il tremble). Il arrive après la dernière pastille et part
/// le premier au repli : la mise en page, elle, ne bouge jamais.
struct BoutonValider: View {
    /// Une durée est tapée.
    let pret: Bool
    let visible: Bool
    let rebond: Int
    let reduire: Bool
    let aide: String
    let action: () -> Void

    @State private var survole = false

    private var forme: RoundedRectangle { RoundedRectangle(cornerRadius: 7, style: .continuous) }

    var body: some View {
        Image(systemName: "checkmark")
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(pret ? Palette.fondPastille : Palette.or)
            .frame(width: 26, height: 19)
            .background(forme.fill(pret ? Palette.or : Palette.fondPastille.opacity(0.94)))
            .overlay { forme.strokeBorder(Palette.or.opacity(pret ? 0 : 0.85), lineWidth: 1) }
            .overlay { forme.fill(Color.white.opacity(survole ? 0.12 : 0)) }
            .animation(Mouvements.base(reduire: reduire), value: pret)
            .animation(Mouvements.vif(reduire: reduire), value: survole)
            .environment(\.colorScheme, .dark)
            .contentShape(Rectangle())
            .onHover { survole = $0 }
            .onTapGesture(perform: action)
            .help(aide)
            // Il glisse depuis la dernière pastille en grandissant et devient net.
            .scaleEffect(visible || reduire ? 1 : 0.55, anchor: .leading)
            .offset(x: visible || reduire ? 0 : -12)
            .blur(radius: visible || reduire ? 0 : Mouvements.flouApparition)
            .opacity(visible ? 1 : 0)
            .animation(visible ? Mouvements.deploiement(reduire: reduire) : Mouvements.repli(reduire: reduire), value: visible)
            .phaseAnimator([CGFloat(1), Mouvements.echelleRebond(reduire: reduire), 1], trigger: rebond) { contenu, echelle in
                contenu.scaleEffect(echelle)
            } animation: { _ in
                Mouvements.vif(reduire: reduire)
            }
            .accessibilityLabel("Valider la durée")
            .accessibilityAddTraits(.isButton)
            .accessibilityHidden(!visible)
    }
}
