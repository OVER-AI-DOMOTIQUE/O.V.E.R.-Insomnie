import Foundation

/// Écriture JSON atomique des trois fichiers de l'app : fichier temporaire
/// dans le même dossier, puis rename(2). Un plantage en pleine écriture ne
/// laisse jamais un fichier tronqué.
nonisolated struct Stockage: Sendable {
    let chemins: Chemins

    /// Dates au format ISO 8601 (`2026-12-18T07:00:00Z`) pour que le script
    /// de secours les lise avec `date -j -f`.
    static func encodeur() -> JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }

    static func decodeur() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }

    /// nil quand le fichier n'existe pas ; une erreur s'il est illisible.
    func lire<T: Decodable>(_ type: T.Type, depuis url: URL) throws -> T? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let donnees = try Data(contentsOf: url)
        return try Stockage.decodeur().decode(T.self, from: donnees)
    }

    func ecrire<T: Encodable>(_ valeur: T, vers url: URL) throws {
        let donnees = try Stockage.encodeur().encode(valeur)
        let dossier = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
        let temporaire = dossier.appendingPathComponent(".\(url.lastPathComponent).tmp-\(UUID().uuidString)")
        try donnees.write(to: temporaire)
        if rename(temporaire.path, url.path) != 0 {
            let code = errno
            try? FileManager.default.removeItem(at: temporaire)
            throw ErreurStockage.renommage(url.path, String(cString: strerror(code)))
        }
    }

    /// Un fichier absent n'est pas une erreur.
    func supprimer(_ url: URL) throws {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        try FileManager.default.removeItem(at: url)
    }

    // MARK: Fichiers de l'app

    func chargerSession() throws -> Session? { try lire(Session.self, depuis: chemins.fichierSession) }
    func enregistrerSession(_ s: Session) throws { try ecrire(s, vers: chemins.fichierSession) }
    func supprimerSession() throws { try supprimer(chemins.fichierSession) }

    /// Ne déplace ni ne réécrit jamais un journal illisible : c'est la seule
    /// trace de ce qu'une exécution précédente a changé.
    func chargerEtat() throws -> EtatMachine? {
        do {
            return try lire(EtatMachine.self, depuis: chemins.fichierEtat)
        } catch is DecodingError {
            throw ErreurStockage.journalIllisible(chemins.fichierEtat.path)
        }
    }
    func enregistrerEtat(_ e: EtatMachine) throws { try ecrire(e, vers: chemins.fichierEtat) }

    func chargerReglages() throws -> Reglages? { try lire(Reglages.self, depuis: chemins.fichierReglages) }
    func enregistrerReglages(_ r: Reglages) throws { try ecrire(r, vers: chemins.fichierReglages) }
}

nonisolated enum ErreurStockage: Error, LocalizedError {
    case renommage(String, String)
    case journalIllisible(String)

    var errorDescription: String? {
        switch self {
        case let .renommage(chemin, raison):
            return "écriture de \(chemin) impossible : \(raison)"
        case let .journalIllisible(chemin):
            return "\(chemin) est illisible ; il est laissé tel quel"
        }
    }
}
