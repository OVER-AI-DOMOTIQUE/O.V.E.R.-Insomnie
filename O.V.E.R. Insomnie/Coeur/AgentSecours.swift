import Foundation

nonisolated struct ErreurAgent: Error, LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

/// Garde chargé l'agent launchd qui lance secours.sh au démarrage puis
/// toutes les 60 s. Une session ne désactive jamais la veille tant que cet
/// agent n'est pas confirmé chargé.
nonisolated struct AgentSecours: Sendable {
    static let intervalle = 60
    static let launchctl = "/bin/launchctl"

    let chemins: Chemins

    private var domaine: String { "gui/\(getuid())" }
    private var cible: String { "\(domaine)/\(Chemins.etiquetteAgent)" }

    /// Écrit (ou met à jour) le script de secours dans Application Support.
    func installerScript() throws {
        try chemins.creerDossiers()
        let url = chemins.scriptSecours
        let voulu = Data(ScriptSecours.contenu.utf8)
        if (try? Data(contentsOf: url)) != voulu {
            try voulu.write(to: url, options: .atomic)
        }
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
    }

    /// S'assure que l'agent tourne avec le bon plist. Rapide quand c'est déjà le cas.
    func armer() async throws {
        try installerScript()
        let voulu = Self.plist(script: chemins.scriptSecours.path, journal: chemins.journaux.appendingPathComponent("secours.log").path)
        if plistSurDisqueCorrespond(voulu), try await estCharge() { return }

        let donnees = try PropertyListSerialization.data(fromPropertyList: voulu, format: .xml, options: 0)
        try donnees.write(to: chemins.plistAgent, options: .atomic)
        // Décharger l'ancienne version (sans effet si rien n'est chargé), puis charger.
        _ = try? await Commande.executer(Self.launchctl, ["bootout", cible], delai: 15)
        var derniereErreur = ""
        for essai in 1...4 {
            let r = try await Commande.executer(Self.launchctl, ["bootstrap", domaine, chemins.plistAgent.path], delai: 15)
            if r.reussi {
                Historique.info("agent de secours chargé")
                return
            }
            derniereErreur = r.erreurs.trimmingCharacters(in: .whitespacesAndNewlines)
            // launchd peut mettre un instant à finir le déchargement.
            try await Task.sleep(for: .milliseconds(400 * essai))
        }
        throw ErreurAgent(message: "launchctl bootstrap a échoué : \(derniereErreur)")
    }

    func estCharge() async throws -> Bool {
        try await Commande.executer(Self.launchctl, ["print", cible], delai: 15).reussi
    }

    /// Décharge l'agent et retire son plist (désinstallation).
    func retirer() async {
        _ = try? await Commande.executer(Self.launchctl, ["bootout", cible], delai: 15)
        try? FileManager.default.removeItem(at: chemins.plistAgent)
    }

    static func plist(script: String, journal: String) -> [String: Any] {
        [
            "Label": Chemins.etiquetteAgent,
            "ProgramArguments": ["/bin/bash", script],
            "RunAtLoad": true,
            "StartInterval": intervalle,
            "ProcessType": "Background",
            "StandardOutPath": journal,
            "StandardErrorPath": journal,
        ]
    }

    private func plistSurDisqueCorrespond(_ voulu: [String: Any]) -> Bool {
        guard let donnees = try? Data(contentsOf: chemins.plistAgent),
              let lu = try? PropertyListSerialization.propertyList(from: donnees, format: nil) as? [String: Any]
        else { return false }
        return NSDictionary(dictionary: lu).isEqual(to: voulu)
    }
}
