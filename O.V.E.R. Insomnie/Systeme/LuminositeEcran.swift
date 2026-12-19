import CoreGraphics
import Foundation

/// Erreur de la luminosité de l'écran : le texte dit tout.
nonisolated struct ErreurLuminosite: Error, LocalizedError, Sendable {
    let quoi: String
    var errorDescription: String? { quoi }
}

/// La luminosité de l'écran intégré, par DisplayServices, le framework privé
/// qu'utilisent les touches de luminosité de macOS. Les fonctions sont
/// cherchées une seule fois ; un macOS qui en retire une fait échouer chaque
/// appel avec une erreur au journal, jamais un plantage.
final class LuminositeEcran {
    private typealias FonctionLire = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias FonctionRegler = @convention(c) (CGDirectDisplayID, Float) -> Int32
    private typealias FonctionReglable = @convention(c) (CGDirectDisplayID) -> Bool

    private struct Fonctions {
        let lire: FonctionLire
        let regler: FonctionRegler
        let reglable: FonctionReglable
    }

    private static let cheminFramework = "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices"
    private var resolu: Result<Fonctions, ErreurLuminosite>?

    /// 0…1.
    func lire() throws -> Float {
        let f = try fonctions()
        let ecran = try ecranReglable(f)
        var valeur: Float = 0
        let code = f.lire(ecran, &valeur)
        guard code == 0 else { throw ErreurLuminosite(quoi: "DisplayServicesGetBrightness a échoué (\(code))") }
        return valeur
    }

    func regler(_ valeur: Float) throws {
        let f = try fonctions()
        let ecran = try ecranReglable(f)
        let code = f.regler(ecran, min(max(valeur, 0), 1))
        guard code == 0 else { throw ErreurLuminosite(quoi: "DisplayServicesSetBrightness a échoué (\(code))") }
    }

    /// Vrai quand ce Mac a un écran intégré dont l'app sait régler la luminosité.
    var disponible: Bool { (try? lire()) != nil }

    // MARK: Privé

    private func fonctions() throws -> Fonctions {
        if let resolu { return try resolu.get() }
        let r = Self.resoudre()
        resolu = r
        return try r.get()
    }

    private static func resoudre() -> Result<Fonctions, ErreurLuminosite> {
        guard let poignee = dlopen(cheminFramework, RTLD_LAZY) else {
            return .failure(ErreurLuminosite(quoi: "DisplayServices.framework introuvable"))
        }
        func symbole<T>(_ nom: String) throws -> T {
            guard let pointeur = dlsym(poignee, nom) else {
                throw ErreurLuminosite(quoi: "DisplayServices n'a pas \(nom)")
            }
            return unsafeBitCast(pointeur, to: T.self)
        }
        do {
            return .success(Fonctions(
                lire: try symbole("DisplayServicesGetBrightness"),
                regler: try symbole("DisplayServicesSetBrightness"),
                reglable: try symbole("DisplayServicesCanChangeBrightness")
            ))
        } catch {
            return .failure(error as? ErreurLuminosite ?? ErreurLuminosite(quoi: error.localizedDescription))
        }
    }

    private func ecranReglable(_ f: Fonctions) throws -> CGDirectDisplayID {
        let ecran = Self.ecranIntegre()
        guard f.reglable(ecran) else {
            throw ErreurLuminosite(quoi: "la luminosité de l'écran \(ecran) n'est pas réglable")
        }
        return ecran
    }

    /// L'écran intégré parmi les écrans branchés ; à défaut, l'écran principal.
    private static func ecranIntegre() -> CGDirectDisplayID {
        let principal = CGMainDisplayID()
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var nombre: UInt32 = 0
        guard CGGetOnlineDisplayList(UInt32(ids.count), &ids, &nombre) == .success else { return principal }
        return ids.prefix(Int(nombre)).first { CGDisplayIsBuiltin($0) != 0 } ?? principal
    }
}
