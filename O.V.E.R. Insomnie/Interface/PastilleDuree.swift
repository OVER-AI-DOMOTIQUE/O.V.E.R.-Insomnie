import Foundation
import SwiftUI

/// Une des pastilles Jours · Heures · Minutes de la barre des menus :
/// rectangle arrondi sombre, nom de l'unité en invite puis la valeur avec
/// son unité (« 4 h »), anneau doré quand elle a le focus, rebond au focus
/// et tremblement sur une touche refusée. Le survol de la souris la
/// sélectionne (géré par le contrôleur), un clic aussi.
///
/// Sa largeur est fixe (celle de l'invite au poids du texte tapé) : taper un
/// chiffre ne change jamais la mise en page, donc la barre ne bouge pas.
struct PastilleDuree: View {
    let champ: SaisieDuree.Champ
    let texte: String?
    let active: Bool
    let valide: Bool
    let haloVisible: Bool
    let rebondFocus: Int
    let rebondRefus: Int
    let reduire: Bool
    let toucher: () -> Void

    private var forme: RoundedRectangle { RoundedRectangle(cornerRadius: 7, style: .continuous) }
    private var estInvite: Bool { texte == nil }
    private var anneauVisible: Bool { active && haloVisible }

    var body: some View {
        ZStack {
            // L'emplacement : l'invite et la plus grande valeur (« 59 min »),
            // posées invisibles au poids du texte tapé ; la plus large gagne.
            Text(champ.invite)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .padding(.horizontal, 10)
                .hidden()
            Text(champ.texteLePlusLarge)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .padding(.horizontal, 10)
                .hidden()
            Text(texte ?? champ.invite)
                .font(.system(size: 12, weight: estInvite ? .regular : .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(estInvite ? Color.white.opacity(0.45) : Color.white)
                .contentTransition(.numericText())
                .animation(Mouvements.base(reduire: reduire), value: texte)
        }
        .frame(minWidth: 28)
        .frame(height: 19)
        .background(forme.fill(Palette.fondPastille.opacity(0.94)))
        .overlay { forme.strokeBorder(Color.white.opacity(0.10), lineWidth: 0.5) }
        .overlay {
            forme
                .strokeBorder(Palette.or.opacity(anneauVisible ? 1 : 0), lineWidth: 1.5)
                .animation(Mouvements.base(reduire: reduire), value: anneauVisible)
        }
        .overlay { forme.strokeBorder(Palette.rouge.opacity(valide ? 0 : 0.9), lineWidth: 1) }
        .environment(\.colorScheme, .dark)
        .contentShape(Rectangle())
        .help(champ.aide)
        .onTapGesture(perform: toucher)
        .phaseAnimator([CGFloat(1), Mouvements.echelleRebond(reduire: reduire), 1], trigger: active ? rebondFocus : 0) { contenu, echelle in
            contenu.scaleEffect(echelle)
        } animation: { _ in
            Mouvements.vif(reduire: reduire)
        }
        .phaseAnimator([CGFloat(0), reduire ? 0 : -3, reduire ? 0 : 3, 0], trigger: active ? rebondRefus : 0) { contenu, decalage in
            contenu.offset(x: decalage)
        } animation: { _ in
            Mouvements.vif(reduire: reduire)
        }
    }
}
