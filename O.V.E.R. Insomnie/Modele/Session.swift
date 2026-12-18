import Foundation

/// Une session active. Seule `fin` garde la veille désactivée ; le reste
/// sert au compte à rebours et à l'historique des prolongations.
nonisolated struct Session: Codable, Equatable, Sendable {
    var debut: Date
    var fin: Date
    /// Chaque prolongation appliquée, dans l'ordre, en secondes.
    var prolongations: [TimeInterval] = []

    /// Secondes restantes avant `fin`, jamais négatives.
    func restant(a maintenant: Date) -> TimeInterval {
        CalculsSession.restant(jusqua: fin, a: maintenant)
    }

    func estExpiree(a maintenant: Date) -> Bool {
        fin.timeIntervalSince(maintenant) <= 0
    }

    /// Forme du compte à rebours, tirée de la durée totale : elle survit à
    /// un redémarrage de l'app sans champ de plus dans le fichier.
    var forme: FormeCompteARebours {
        FormeCompteARebours(dureeInitiale: fin.timeIntervalSince(debut))
    }
}
