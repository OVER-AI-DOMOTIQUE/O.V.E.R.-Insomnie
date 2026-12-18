import Foundation

nonisolated struct ErreurGardeSommeil: Error, LocalizedError {
    let commande: String
    let statut: Int32
    let detail: String

    var errorDescription: String? {
        let propre = detail.trimmingCharacters(in: .whitespacesAndNewlines)
        var message = "« \(commande) » a échoué (code \(statut))"
        if !propre.isEmpty { message += " : \(propre)" }
        if propre.contains("password") || propre.contains("sudo") {
            message += " — les droits administrateur ne sont pas installés"
        }
        return message
    }
}

/// Les seules choses que l'app fait en administrateur : les 4 commandes
/// `pmset` autorisées par /etc/sudoers.d/over-insomnie.
nonisolated enum GardeSommeil {
    static let sudo = "/usr/bin/sudo"
    static let pmset = "/usr/bin/pmset"
    /// pmset répond en moins d'une seconde ; un powerd bloqué ne doit pas
    /// bloquer une fin de session.
    static let delai: TimeInterval = 20

    static func desactiverVeille(_ oui: Bool) async throws {
        try await pmsetAdministrateur(["-a", "disablesleep", oui ? "1" : "0"])
    }

    static func economieEnergie(_ oui: Bool) async throws {
        try await pmsetAdministrateur(["-b", "lowpowermode", oui ? "1" : "0"])
    }

    /// Ce que `pmset -g` dit de la veille en ce moment.
    static func veilleDesactivee() async throws -> Bool {
        let r = try await Commande.executer(pmset, ["-g"], delai: delai)
        guard r.reussi else { throw ErreurGardeSommeil(commande: "pmset -g", statut: r.statut, detail: r.erreurs) }
        return analyserVeilleDesactivee(r.sortie)
    }

    /// Mode Économie d'énergie sur batterie ; nil s'il est illisible
    /// (un Mac de bureau, par exemple). Illisible ne veut pas dire désactivé.
    static func economieActive() async throws -> Bool? {
        let r = try await Commande.executer(pmset, ["-g", "custom"], delai: delai)
        guard r.reussi else { throw ErreurGardeSommeil(commande: "pmset -g custom", statut: r.statut, detail: r.erreurs) }
        return analyserEconomie(r.sortie)
    }

    /// Vrai quand la règle sudoers laisse passer pmset sans mot de passe.
    static func droitsInstalles() async -> Bool {
        guard let r = try? await Commande.executer(sudo, ["-n", "-l", pmset, "-a", "disablesleep", "0"], delai: 10) else {
            return false
        }
        return r.reussi
    }

    /// Vrai quand une ligne de `pmset -g` commence par `SleepDisabled` suivi de `1`.
    static func analyserVeilleDesactivee(_ texte: String) -> Bool {
        for ligneBrute in texte.split(whereSeparator: \.isNewline) {
            let morceaux = ligneBrute.split(whereSeparator: { $0 == " " || $0 == "\t" })
            guard morceaux.count >= 2, morceaux[0] == "SleepDisabled" else { continue }
            return morceaux[1] == "1"
        }
        return false
    }

    /// `lowpowermode` dans la partie « Battery Power: » de `pmset -g custom`.
    static func analyserEconomie(_ texte: String) -> Bool? {
        var dansBatterie = false
        for ligneBrute in texte.split(whereSeparator: \.isNewline) {
            let ligne = ligneBrute.trimmingCharacters(in: .whitespaces)
            if ligne.hasSuffix(":") {
                dansBatterie = ligne == "Battery Power:"
                continue
            }
            guard dansBatterie else { continue }
            let morceaux = ligne.split(whereSeparator: { $0 == " " || $0 == "\t" })
            guard morceaux.count >= 2, morceaux[0] == "lowpowermode" else { continue }
            switch morceaux[1] {
            case "1": return true
            case "0": return false
            default: return nil
            }
        }
        return nil
    }

    /// `sudo -n` : ne demande jamais de mot de passe. Sans la règle sudoers,
    /// l'appel échoue tout de suite avec un message lisible.
    private static func pmsetAdministrateur(_ arguments: [String]) async throws {
        let complet = [pmset] + arguments
        let r = try await Commande.executer(sudo, ["-n"] + complet, delai: delai)
        guard r.reussi else {
            throw ErreurGardeSommeil(commande: "sudo -n " + complet.joined(separator: " "), statut: r.statut, detail: r.erreurs)
        }
    }
}
