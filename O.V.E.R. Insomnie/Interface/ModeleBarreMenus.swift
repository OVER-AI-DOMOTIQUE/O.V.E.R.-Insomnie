import Foundation
import Observation

/// État de l'interface de la barre des menus. Le contrôleur le modifie, les
/// vues le lisent. Le contenu (pastilles visibles, focus, saisie) change dans
/// des animations ; la mise en page (phase, emplacements, erreur) hors de
/// toute animation, pour que la largeur de l'élément change une seule fois
/// à l'ouverture et une seule fois à la fermeture.
@Observable
final class ModeleBarreMenus {
    nonisolated enum Mode: Equatable, Sendable {
        /// Entrée démarre une session.
        case demarrage
        /// Entrée prolonge la session en cours.
        case prolongation
    }

    nonisolated enum Phase: Equatable, Sendable {
        case repos
        case saisie(Mode)
        /// Entrée a été pressée ; le gestionnaire n'a pas encore confirmé la session.
        case demarrage
        case enCours

        var estSaisie: Bool {
            if case .saisie = self { return true }
            return false
        }
    }

    nonisolated enum Action: Equatable, Sendable {
        case lancer(TimeInterval)
        /// Rien d'exploitable : la pastille active tremble.
        case refuser
    }

    /// Entrée sans rien taper lance la durée par défaut. En prolongation, il
    /// n'y a pas de durée évidente : la pastille tremble.
    static func action(mode: Mode, tape: TimeInterval?, parDefaut: TimeInterval) -> Action {
        if let tape { return .lancer(tape) }
        guard mode == .demarrage, parDefaut > 0 else { return .refuser }
        return .lancer(parDefaut)
    }

    static let texteDemarrage = "Démarrage\u{2026}"
    static let texteEchec = "Impossible de démarrer"

    var phase: Phase = .repos
    var erreurDemarrage: String?
    var erreurVisible: Bool { erreurDemarrage != nil && phase.estSaisie }
    var saisie = SaisieDuree()
    var champActif: SaisieDuree.Champ = .heures
    /// Les trois emplacements sont dans la mise en page.
    var emplacementsPresents = false
    /// Combien d'emplacements montrent leur pastille (0…3), pas à pas.
    var pastillesVisibles = 0
    /// Une fermeture replie les pastilles vers le logo.
    var repliEnCours = false
    /// Le halo de focus apparaît une fois les pastilles posées.
    var focusVisible = false
    /// Compte à rebours affiché pendant que le gestionnaire démarre la session.
    var compteProvisoire: String?
    var projection: Projection?

    // Déclencheurs d'animation : les vues rebondissent quand ils changent.
    var rebondLogo = 0
    /// Rebond du bouton ✓ quand on clique dessus.
    var rebondValider = 0
    var rebondFocus = 0
    var rebondRefus = 0

    var mode: Mode? {
        if case let .saisie(m) = phase { return m }
        return nil
    }

    /// La session qu'un démarrage va donner, réduite à ce dont le compte à
    /// rebours a besoin : même échéance, même forme.
    nonisolated struct Projection: Equatable, Sendable {
        let fin: Date
        let forme: FormeCompteARebours

        func compte(a maintenant: Date) -> String {
            CalculsSession.texteCompteARebours(restant: CalculsSession.restant(jusqua: fin, a: maintenant), forme: forme)
        }
    }

    static func projeter(maintenant: Date, duree: TimeInterval, maximum: TimeInterval) -> Projection {
        let s = CalculsSession.nouvelleSession(maintenant: maintenant, duree: duree, maximum: maximum)
        return Projection(fin: s.fin, forme: s.forme)
    }
}
