import Foundation
import UserNotifications

/// Notifications de l'app : fin de session, rappel des 5 minutes, erreurs.
final class Notificateur {
    private var autorisationDemandee = false

    /// Hors d'un paquet .app (aperçus Xcode), UNUserNotificationCenter plante :
    /// on se contente alors du journal.
    private var disponible: Bool {
        Bundle.main.bundleIdentifier != nil && Bundle.main.bundleURL.pathExtension == "app"
    }

    func demanderAutorisation() {
        guard disponible, !autorisationDemandee else { return }
        autorisationDemandee = true
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { accorde, erreur in
            if let erreur {
                Historique.erreur("autorisation des notifications : \(erreur.localizedDescription)")
            } else {
                Historique.info("notifications \(accorde ? "autorisées" : "refusées")")
            }
        }
    }

    func publier(titre: String, texte: String, identifiant: String = UUID().uuidString) {
        Historique.info("notification : \(titre) — \(texte)")
        guard disponible else { return }
        demanderAutorisation()
        let contenu = UNMutableNotificationContent()
        contenu.title = titre
        contenu.body = texte
        let requete = UNNotificationRequest(identifier: identifiant, content: contenu, trigger: nil)
        UNUserNotificationCenter.current().add(requete) { erreur in
            if let erreur { Historique.erreur("notification non envoyée : \(erreur.localizedDescription)") }
        }
    }
}

/// Un seul minuteur, 5 minutes avant la fin, qui prévient de l'échéance.
/// Recalé à chaque prolongation, annulé à la fin de la session.
final class Rappel {
    static let avance: TimeInterval = 5 * 60

    private let notificateur: Notificateur
    private var minuteur: Timer?
    private var prevuPour: Date?

    init(notificateur: Notificateur) {
        self.notificateur = notificateur
    }

    func caler(sur fin: Date?) {
        guard let fin else {
            annuler()
            return
        }
        let moment = fin.addingTimeInterval(-Self.avance)
        if prevuPour == moment { return }
        minuteur?.invalidate()
        guard moment > Date() else {
            minuteur = nil
            prevuPour = nil
            return
        }
        let m = Timer(fire: moment, interval: 0, repeats: false) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in self.declencher(fin: fin) }
        }
        m.tolerance = 5
        RunLoop.main.add(m, forMode: .common)
        minuteur = m
        prevuPour = moment
    }

    func annuler() {
        minuteur?.invalidate()
        minuteur = nil
        prevuPour = nil
    }

    private func declencher(fin: Date) {
        minuteur = nil
        prevuPour = nil
        let heure = fin.formatted(date: .omitted, time: .shortened)
        notificateur.publier(
            titre: "Plus que 5 minutes",
            texte: "La veille revient à \(heure). Clique sur le compte à rebours pour prolonger.",
            identifiant: "insomnie.rappel"
        )
    }
}
