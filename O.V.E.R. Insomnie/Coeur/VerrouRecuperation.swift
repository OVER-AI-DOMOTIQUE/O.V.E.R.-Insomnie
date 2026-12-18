import Darwin
import Foundation

/// Exclusion mutuelle entre l'app et le script de secours sur le journal :
/// lire, décider, changer le Mac, écrire, en une seule opération.
///
/// flock(2) sur un fichier jamais supprimé, pour que les deux côtés
/// verrouillent le même fichier. Le verrou meurt avec son détenteur : un
/// plantage ne peut pas le laisser bloqué. Le script prend le même verrou
/// avec `lockf -k`.
nonisolated enum ErreurVerrou: Error, LocalizedError {
    case occupe(secondes: TimeInterval)
    case ouverture(String)

    var errorDescription: String? {
        switch self {
        case let .occupe(secondes):
            return "le verrou de récupération est encore pris après \(Int(secondes)) s (le script de secours tourne ?)"
        case let .ouverture(raison):
            return "ouverture du verrou impossible : \(raison)"
        }
    }
}

/// Un verrou tenu. Le relâcher deux fois est sans effet ; le perdre le relâche.
nonisolated final class PoigneeVerrou: @unchecked Sendable {
    private let mutex = NSLock()
    private var descripteur: Int32

    fileprivate init(descripteur: Int32) { self.descripteur = descripteur }

    func liberer() {
        mutex.withLock {
            guard descripteur >= 0 else { return }
            flock(descripteur, LOCK_UN)
            close(descripteur)
            descripteur = -1
        }
    }

    deinit { liberer() }
}

nonisolated struct VerrouRecuperation: Sendable {
    let chemin: String

    init(url: URL) { chemin = url.path }

    /// nil quand quelqu'un d'autre le tient. Ne bloque jamais.
    func essayer() throws -> PoigneeVerrou? {
        // O_CLOEXEC : les programmes lancés (pmset) n'héritent pas du verrou.
        let fd = open(chemin, O_RDWR | O_CREAT | O_CLOEXEC, 0o644)
        guard fd >= 0 else { throw ErreurVerrou.ouverture(String(cString: strerror(errno))) }
        if flock(fd, LOCK_EX | LOCK_NB) == 0 { return PoigneeVerrou(descripteur: fd) }
        let code = errno
        close(fd)
        if code == EWOULDBLOCK { return nil }
        throw ErreurVerrou.ouverture(String(cString: strerror(code)))
    }

    /// Réessaie toutes les 50 ms sans bloquer le fil principal. Au-delà du
    /// délai, l'appelant ne doit rien faire, jamais agir sans le verrou.
    func prendre(delai: TimeInterval) async throws -> PoigneeVerrou {
        let limite = Date().addingTimeInterval(delai)
        while true {
            if let poignee = try essayer() { return poignee }
            guard Date() < limite else { throw ErreurVerrou.occupe(secondes: delai) }
            try await Task.sleep(for: .milliseconds(50))
        }
    }
}
