import Foundation
import os

/// Journal de l'app : la console de macOS plus une ligne dans insomnie.log,
/// fichier partagé avec le script de secours pour qu'un seul fichier raconte tout.
nonisolated enum Historique {
    private static let console = Logger(subsystem: "fr.iaover.insomnie", category: "coeur")
    private static let verrou = NSLock()

    static func info(_ message: String) {
        console.info("\(message, privacy: .public)")
        ecrire(niveau: "info", message)
    }

    static func erreur(_ message: String) {
        console.error("\(message, privacy: .public)")
        ecrire(niveau: "erreur", message)
    }

    private static func ecrire(niveau: String, _ message: String) {
        let horodatage = ISO8601DateFormatter().string(from: Date())
        let ligne = "\(horodatage) [\(niveau)] app : \(message)\n"
        verrou.lock()
        defer { verrou.unlock() }
        let chemins = Chemins.standard
        do {
            try FileManager.default.createDirectory(at: chemins.journaux, withIntermediateDirectories: true)
            let url = chemins.fichierHistorique
            if !FileManager.default.fileExists(atPath: url.path) {
                FileManager.default.createFile(atPath: url.path, contents: nil)
            }
            let poignee = try FileHandle(forWritingTo: url)
            defer { try? poignee.close() }
            try poignee.seekToEnd()
            try poignee.write(contentsOf: Data(ligne.utf8))
        } catch {
            console.error("écriture de insomnie.log impossible : \(error.localizedDescription, privacy: .public)")
        }
    }
}
