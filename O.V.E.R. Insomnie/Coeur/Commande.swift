import Foundation

nonisolated struct ResultatCommande: Sendable {
    let statut: Int32
    let sortie: String
    let erreurs: String

    var reussi: Bool { statut == 0 }
}

nonisolated enum ErreurCommande: Error, LocalizedError {
    case lancement(programme: String, raison: String)
    case delaiDepasse(programme: String, secondes: TimeInterval)

    var errorDescription: String? {
        switch self {
        case let .lancement(programme, raison):
            return "impossible de lancer \(programme) : \(raison)"
        case let .delaiDepasse(programme, secondes):
            return "\(programme) n'a pas fini en \(Int(secondes)) s"
        }
    }
}

/// Lance un programme par son chemin absolu (jamais un shell), lit ses
/// sorties et l'arrête s'il dépasse le délai.
nonisolated enum Commande {
    static func executer(_ programme: String, _ arguments: [String], delai: TimeInterval = 20) async throws -> ResultatCommande {
        try await withCheckedThrowingContinuation { suite in
            DispatchQueue.global(qos: .userInitiated).async {
                let processus = Process()
                processus.executableURL = URL(fileURLWithPath: programme)
                processus.arguments = arguments
                processus.standardInput = FileHandle.nullDevice
                let tuyauSortie = Pipe()
                let tuyauErreurs = Pipe()
                processus.standardOutput = tuyauSortie
                processus.standardError = tuyauErreurs

                do {
                    try processus.run()
                } catch {
                    suite.resume(throwing: ErreurCommande.lancement(programme: programme, raison: error.localizedDescription))
                    return
                }

                let boite = BoiteProcessus(processus)
                let coupure = DispatchWorkItem {
                    guard boite.processus.isRunning else { return }
                    boite.marquerDepasse()
                    boite.processus.terminate()
                    DispatchQueue.global().asyncAfter(deadline: .now() + 1) {
                        if boite.processus.isRunning { kill(boite.processus.processIdentifier, SIGKILL) }
                    }
                }
                DispatchQueue.global().asyncAfter(deadline: .now() + delai, execute: coupure)

                // Les deux tuyaux sont lus en même temps : aucun ne peut se
                // remplir et bloquer le programme.
                let erreurs = BoiteDonnees()
                let poigneeErreurs = tuyauErreurs.fileHandleForReading
                let groupe = DispatchGroup()
                groupe.enter()
                DispatchQueue.global(qos: .userInitiated).async {
                    erreurs.donnees = poigneeErreurs.readDataToEndOfFile()
                    groupe.leave()
                }
                let sortie = tuyauSortie.fileHandleForReading.readDataToEndOfFile()
                groupe.wait()
                processus.waitUntilExit()
                coupure.cancel()

                if boite.depasse {
                    suite.resume(throwing: ErreurCommande.delaiDepasse(programme: programme, secondes: delai))
                    return
                }
                suite.resume(returning: ResultatCommande(
                    statut: processus.terminationStatus,
                    sortie: String(decoding: sortie, as: UTF8.self),
                    erreurs: String(decoding: erreurs.donnees, as: UTF8.self)
                ))
            }
        }
    }
}

/// Partage le processus et l'indicateur de dépassement entre les files.
nonisolated private final class BoiteProcessus: @unchecked Sendable {
    let processus: Process
    private let verrou = NSLock()
    private var _depasse = false

    init(_ processus: Process) { self.processus = processus }

    func marquerDepasse() { verrou.withLock { _depasse = true } }
    var depasse: Bool { verrou.withLock { _depasse } }
}

nonisolated private final class BoiteDonnees: @unchecked Sendable {
    var donnees = Data()
}
