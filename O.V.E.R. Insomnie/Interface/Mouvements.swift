import AppKit
import Foundation
import SwiftUI

/// Toutes les animations de la barre des menus, au même endroit.
///
/// Des ressorts partout, sauf trois exceptions : le repli des pastilles suit
/// une courbe de durée fixe (on sait exactement quand la dernière a disparu),
/// l'œil s'ouvre et se ferme en deux temps sur des courbes lentes, et avec
/// « Réduire les animations » tout devient un court fondu.
enum Mouvements {
    static let base: Animation = .spring(response: 0.35, dampingFraction: 0.72)
    /// Rebonds de focus et clics : plus vif, avec un léger dépassement.
    static let vif: Animation = .spring(response: 0.25, dampingFraction: 0.6)
    /// Un chiffre du compte à rebours ; doit se poser bien avant la seconde suivante.
    static let tic: Animation = .spring(response: 0.18, dampingFraction: 0.85)
    /// Durée d'appui sur le rond pour arrêter la session.
    static let dureeMaintien: TimeInterval = 0.6
    /// Écart entre deux pastilles qui apparaissent.
    static let decalage: TimeInterval = 0.09
    /// Les pastilles, le ✓, le compte à rebours et le bouton d'arrêt qui
    /// arrivent : un ressort plus lent que `base`, pour qu'on les voie sortir du logo.
    static let deploiement: Animation = .spring(response: 0.6, dampingFraction: 0.78)
    /// Flou d'un élément qui arrive ou qui part.
    static let flouApparition: CGFloat = 3
    /// Taille atteinte par une pastille qui rebondit.
    static let depassement: CGFloat = 1.06
    /// Remplace chaque ressort quand « Réduire les animations » est activé.
    static let reduit: Animation = .easeInOut(duration: 0.15)

    /// Repli : chaque pastille glisse vers le logo en rétrécissant à 0,6 et
    /// en s'effaçant, sur une même courbe de durée fixe.
    static let dureeRepli: TimeInterval = 0.45
    static let repliCourbe: Animation = .easeInOut(duration: dureeRepli)
    static let echelleRepli: CGFloat = 0.6
    static let dureeRepliReduit: TimeInterval = 0.2
    static let repliReduitCourbe: Animation = .easeInOut(duration: dureeRepliReduit)
    /// Marge après la dernière pastille avant de retirer les emplacements.
    static let margeRepli: TimeInterval = 0.04

    // Le clignement de l'œil, en deux temps pour qu'on le voie à 20 points :
    // il s'entrouvre, marque un temps, puis s'ouvre grand (1,6 s) ; il
    // s'alourdit, marque un temps, puis se ferme (1,5 s).
    static let etapesOuverture: [EtapeOeil] = [
        EtapeOeil(valeur: 0.35, animation: .easeOut(duration: 0.45), attente: 0.6),
        EtapeOeil(valeur: 1, animation: .easeInOut(duration: 1.0), attente: 1.0),
    ]
    static let etapesFermeture: [EtapeOeil] = [
        EtapeOeil(valeur: 0.5, animation: .easeInOut(duration: 0.6), attente: 0.8),
        EtapeOeil(valeur: 0, animation: .easeIn(duration: 0.7), attente: 0.7),
    ]
    static let ouverture: Animation = .spring(response: 0.95, dampingFraction: 0.9)
    static let fermeture: Animation = .spring(response: 0.8, dampingFraction: 0.95)
    static let clignementReduit: Animation = .easeInOut(duration: 0.3)
    static let pupilleOuverture: Animation = .spring(response: 0.5, dampingFraction: 0.6).delay(0.2)
    static let pupilleFermeture: Animation = .easeOut(duration: 0.4)
    /// Taille de la pupille dans l'œil fermé.
    static let echellePupilleFermee: CGFloat = 0.6

    /// Réglage « Réduire les animations » de macOS, lu à chaque fois.
    static var reduire: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    static func base(reduire: Bool = Mouvements.reduire) -> Animation { reduire ? reduit : base }
    static func deploiement(reduire: Bool = Mouvements.reduire) -> Animation { reduire ? reduit : deploiement }
    static func vif(reduire: Bool = Mouvements.reduire) -> Animation { reduire ? reduit : vif }
    static func tic(reduire: Bool = Mouvements.reduire) -> Animation { reduire ? reduit : tic }
    static func repli(reduire: Bool = Mouvements.reduire) -> Animation { reduire ? repliReduitCourbe : repliCourbe }

    static func attenteRepli(reduire: Bool = Mouvements.reduire) -> TimeInterval {
        (reduire ? dureeRepliReduit : dureeRepli) + margeRepli
    }

    static func clignement(ouverture: Bool, reduire: Bool) -> Animation {
        if reduire { return clignementReduit }
        return ouverture ? Self.ouverture : fermeture
    }

    static func pupille(ouverture: Bool, reduire: Bool) -> Animation {
        if reduire { return clignementReduit }
        return ouverture ? pupilleOuverture : pupilleFermeture
    }

    static func delaiDecalage(indice: Int, reduire: Bool = Mouvements.reduire) -> TimeInterval {
        reduire ? 0 : Double(max(indice, 0)) * decalage
    }

    static func echelleRebond(reduire: Bool = Mouvements.reduire) -> CGFloat {
        reduire ? 1 : depassement
    }

    /// Apparition par agrandissement et fondu depuis `ancre`, ou simple fondu.
    static func apparition(echelle: CGFloat, ancre: UnitPoint, reduire: Bool = Mouvements.reduire) -> AnyTransition {
        let animation = deploiement(reduire: reduire)
        if reduire { return .opacity.animation(animation) }
        return .scale(scale: echelle, anchor: ancre).combined(with: .opacity).animation(animation)
    }

    static func transitionPastille(reduire: Bool = Mouvements.reduire) -> AnyTransition {
        apparition(echelle: 0.55, ancre: .leading, reduire: reduire)
    }

    /// Le compte à rebours sort du logo : il glisse vers la droite en
    /// grandissant, net à l'arrivée ; il y rentre de la même façon.
    static func transitionCompte(reduire: Bool = Mouvements.reduire) -> AnyTransition {
        if reduire { return .opacity.animation(Self.reduit) }
        return AnyTransition.modifier(
            active: EffetApparition(flou: flouApparition, decalage: -18, angle: 0),
            identity: EffetApparition(flou: 0, decalage: 0, angle: 0)
        )
        .combined(with: .scale(scale: 0.7, anchor: .leading))
        .combined(with: .opacity)
        .animation(Self.deploiement)
    }

    /// Le bouton d'arrêt arrive juste après le compte à rebours, en tournant
    /// sur lui-même ; il part sans attendre.
    static func transitionAnneau(reduire: Bool = Mouvements.reduire) -> AnyTransition {
        if reduire { return .opacity.animation(Self.reduit) }
        let effet = AnyTransition.modifier(
            active: EffetApparition(flou: flouApparition, decalage: -8, angle: -120),
            identity: EffetApparition(flou: 0, decalage: 0, angle: 0)
        )
        .combined(with: .scale(scale: 0.3, anchor: .center))
        .combined(with: .opacity)
        return .asymmetric(
            insertion: effet.animation(Self.deploiement.delay(0.2)),
            removal: effet.animation(Self.deploiement)
        )
    }
}

/// Une étape du clignement : la paupière va à `valeur` avec `animation`,
/// puis on attend `attente` secondes avant l'étape suivante.
struct EtapeOeil {
    let valeur: CGFloat
    let animation: Animation
    let attente: TimeInterval
}

/// Flou, glissé et rotation d'un élément qui arrive ou qui part.
struct EffetApparition: ViewModifier {
    let flou: CGFloat
    let decalage: CGFloat
    let angle: Double

    func body(content: Content) -> some View {
        content
            .rotationEffect(.degrees(angle))
            .offset(x: decalage)
            .blur(radius: flou)
    }
}
