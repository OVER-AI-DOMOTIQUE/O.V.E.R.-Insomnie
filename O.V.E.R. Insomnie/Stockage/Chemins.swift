import Foundation

/// Tous les emplacements qu'O.V.E.R. Insomnie utilise sur le disque.
///
///   ~/Library/Application Support/O.V.E.R. Insomnie/
///       session.json, etat.json, reglages.json, secours.sh, .verrou
///   ~/Library/Logs/O.V.E.R. Insomnie/insomnie.log
///   ~/Library/LaunchAgents/fr.iaover.insomnie.secours.plist
///   /etc/sudoers.d/over-insomnie (le seul fichier système)
nonisolated struct Chemins: Sendable {
    static let nomDossier = "O.V.E.R. Insomnie"
    static let etiquetteAgent = "fr.iaover.insomnie.secours"
    /// Sans point dans le nom : sudo ignore les fichiers de sudoers.d qui en contiennent un.
    static let fichierSudoers = "/etc/sudoers.d/over-insomnie"

    let supportApp: URL
    let journaux: URL
    let agentsLancement: URL

    static var standard: Chemins {
        let bibliotheque = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library", isDirectory: true)
        return Chemins(
            supportApp: bibliotheque.appendingPathComponent("Application Support/\(nomDossier)", isDirectory: true),
            journaux: bibliotheque.appendingPathComponent("Logs/\(nomDossier)", isDirectory: true),
            agentsLancement: bibliotheque.appendingPathComponent("LaunchAgents", isDirectory: true)
        )
    }

    var fichierSession: URL { supportApp.appendingPathComponent("session.json") }
    var fichierEtat: URL { supportApp.appendingPathComponent("etat.json") }
    var fichierReglages: URL { supportApp.appendingPathComponent("reglages.json") }
    var scriptSecours: URL { supportApp.appendingPathComponent("secours.sh") }
    /// Verrou flock(2) partagé avec le script de secours. Jamais supprimé.
    var fichierVerrou: URL { supportApp.appendingPathComponent(".verrou") }
    var fichierHistorique: URL { journaux.appendingPathComponent("insomnie.log") }
    var plistAgent: URL { agentsLancement.appendingPathComponent("\(Chemins.etiquetteAgent).plist") }

    func creerDossiers() throws {
        for dossier in [supportApp, journaux, agentsLancement] {
            try FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
        }
    }
}
