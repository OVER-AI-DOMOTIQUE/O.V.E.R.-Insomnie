import Foundation

/// Calculs de session, sans horloge ni effet de bord.
nonisolated enum CalculsSession {
    /// Session la plus courte acceptée : une minute.
    static let dureeMinimale: TimeInterval = 60

    static func borner(_ duree: TimeInterval, maximum: TimeInterval) -> TimeInterval {
        min(max(duree, dureeMinimale), max(maximum, dureeMinimale))
    }

    static func nouvelleSession(maintenant: Date, duree: TimeInterval, maximum: TimeInterval) -> Session {
        Session(debut: maintenant, fin: maintenant.addingTimeInterval(borner(duree, maximum: maximum)))
    }

    /// Repousse la fin de `supplement`, jamais au-delà de maintenant + maximum.
    /// Prolonger une session déjà finie repart de maintenant.
    static func prolonger(_ session: Session, de supplement: TimeInterval, maintenant: Date, maximum: TimeInterval) -> Session {
        let base = max(session.fin, maintenant)
        let plafond = maintenant.addingTimeInterval(max(maximum, dureeMinimale))
        let nouvelleFin = min(base.addingTimeInterval(max(supplement, 0)), plafond)
        var s = session
        s.prolongations.append(nouvelleFin.timeIntervalSince(session.fin))
        s.fin = nouvelleFin
        return s
    }

    static func restant(jusqua fin: Date, a maintenant: Date) -> TimeInterval {
        max(fin.timeIntervalSince(maintenant), 0)
    }

    /// Texte à la minute : « 3 j 2 h », « 2 h 14 min », « 14 min », « < 1 min ».
    static func texteRestant(_ intervalle: TimeInterval) -> String {
        let minutesTotales = Int(max(intervalle, 0) / 60)
        if minutesTotales < 1 { return "< 1 min" }
        let jours = minutesTotales / (24 * 60)
        let heures = (minutesTotales % (24 * 60)) / 60
        let minutes = minutesTotales % 60
        if jours > 0 { return heures > 0 ? "\(jours) j \(heures) h" : "\(jours) j" }
        if heures > 0 { return minutes > 0 ? "\(heures) h \(minutes) min" : "\(heures) h" }
        return "\(minutes) min"
    }

    /// Compte à rebours à la seconde, dans une forme fixe pour toute la session.
    /// Les fractions de seconde sont arrondies vers le haut : une session de
    /// 30 minutes s'ouvre sur 30:00 et ne lit 00:00 qu'à l'échéance.
    static func texteCompteARebours(restant: TimeInterval, forme: FormeCompteARebours) -> String {
        let total = Int(max(restant, 0).rounded(.up))
        let secondes = total % 60
        let minutes = (total / 60) % 60
        func horloge(heures: Int) -> String {
            String(format: "%d:%02d:%02d", heures, minutes, secondes)
        }
        switch forme {
        case .jours:
            let jours = total / 86_400
            guard jours > 0 else { return horloge(heures: total / 3600) }
            return "\(jours) j " + horloge(heures: (total % 86_400) / 3600)
        case .heures:
            return horloge(heures: total / 3600)
        case .minutes:
            return String(format: "%02d:%02d", total / 60, secondes)
        }
    }

    /// La prochaine seconde pleine, pour caler le compte à rebours sur l'horloge.
    static func prochaineSeconde(apres maintenant: Date) -> Date {
        Date(timeIntervalSinceReferenceDate: floor(maintenant.timeIntervalSinceReferenceDate) + 1)
    }
}

/// Forme du compte à rebours, choisie une fois d'après la durée initiale :
/// la largeur dans la barre des menus reste stable pendant toute la session.
nonisolated enum FormeCompteARebours: Equatable, Sendable {
    /// `N j H:MM:SS` tant qu'il reste au moins un jour, puis `H:MM:SS`.
    case jours
    /// `H:MM:SS` toute la session.
    case heures
    /// `MM:SS` toute la session.
    case minutes

    init(dureeInitiale: TimeInterval) {
        if dureeInitiale >= 86_400 {
            self = .jours
        } else if dureeInitiale >= 3600 {
            self = .heures
        } else {
            self = .minutes
        }
    }
}
