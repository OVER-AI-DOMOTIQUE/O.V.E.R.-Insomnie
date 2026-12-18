import Foundation
import ObjectiveC

/// Erreur du rétroéclairage : le texte dit tout (framework, classe, méthode).
nonisolated struct ErreurRetroeclairage: Error, LocalizedError, Sendable {
    let quoi: String
    var errorDescription: String? { quoi }
}

/// Les méthodes de `KeyboardBrightnessClient`, la classe privée de
/// CoreBrightness qui règle le rétroéclairage (celle qu'utilisent les
/// touches F5/F6). Rien n'est appelé sans `responds(to:)` d'abord : une
/// méthode renommée par une future version de macOS donne une erreur au
/// journal, jamais un plantage.
@objc protocol PontLuminositeClavier: NSObjectProtocol {
    @objc(copyKeyboardBacklightIDs) func copyKeyboardBacklightIDs() -> NSArray?
    @objc(isKeyboardBuiltIn:) func isKeyboardBuiltIn(_ id: UInt64) -> Bool
    @objc(brightnessForKeyboard:) func brightness(forKeyboard id: UInt64) -> Float
    @objc(setBrightness:forKeyboard:) func setBrightness(_ valeur: Float, forKeyboard id: UInt64) -> Bool
    /// Facultatives : « Régler la luminosité du clavier en faible lumière ».
    @objc(isAutoBrightnessEnabledForKeyboard:) func isAutoBrightnessEnabled(forKeyboard id: UInt64) -> Bool
    @objc(enableAutoBrightness:forKeyboard:) func enableAutoBrightness(_ active: Bool, forKeyboard id: UInt64)
}

/// Ce qu'on lit avant d'éteindre, pour pouvoir tout remettre.
nonisolated struct LectureClavier: Equatable, Sendable {
    /// 0…1.
    let luminosite: Float
    /// Réglage automatique en faible lumière ; nil si macOS ne le dit pas.
    let auto: Bool?
}

/// Le rétroéclairage du clavier intégré.
///
/// Capot fermé avec la veille désactivée, macOS ne l'éteint pas : le capteur
/// de lumière, caché par l'écran, croit même qu'il fait nuit et le rallume.
/// On coupe donc le réglage automatique et on met la luminosité à 0.
final class RetroeclairageClavier {
    private static let cheminFramework = "/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness"
    private static let nomClasse = "KeyboardBrightnessClient"
    private static let methodesObligatoires = [
        "copyKeyboardBacklightIDs", "isKeyboardBuiltIn:", "brightnessForKeyboard:", "setBrightness:forKeyboard:",
    ]
    private var resolu: Result<any PontLuminositeClavier, ErreurRetroeclairage>?

    /// nil quand le Mac n'a pas de clavier rétroéclairé intégré.
    func lire() throws -> LectureClavier? {
        let c = try client()
        guard let id = Self.clavierIntegre(c) else { return nil }
        let auto: Bool? = c.responds(to: NSSelectorFromString("isAutoBrightnessEnabledForKeyboard:"))
            ? c.isAutoBrightnessEnabled(forKeyboard: id) : nil
        return LectureClavier(luminosite: c.brightness(forKeyboard: id), auto: auto)
    }

    func regler(_ valeur: Float) throws {
        let c = try client()
        guard let id = Self.clavierIntegre(c) else { throw ErreurRetroeclairage(quoi: "pas de clavier rétroéclairé intégré") }
        guard c.setBrightness(min(max(valeur, 0), 1), forKeyboard: id) else {
            throw ErreurRetroeclairage(quoi: "setBrightness:forKeyboard: refusé")
        }
    }

    /// Vrai quand ce Mac a un clavier rétroéclairé que l'app sait régler.
    var disponible: Bool { (try? lire()) != nil }

    /// Active ou coupe le réglage automatique. Faux si macOS ne le permet pas.
    @discardableResult
    func reglerAuto(_ active: Bool) -> Bool {
        guard let c = try? client(), let id = Self.clavierIntegre(c),
              c.responds(to: NSSelectorFromString("enableAutoBrightness:forKeyboard:")) else { return false }
        c.enableAutoBrightness(active, forKeyboard: id)
        return true
    }

    // MARK: Privé

    private static func clavierIntegre(_ c: any PontLuminositeClavier) -> UInt64? {
        let ids = (c.copyKeyboardBacklightIDs() as? [NSNumber])?.map(\.uint64Value) ?? []
        return ids.first { c.isKeyboardBuiltIn($0) }
    }

    private func client() throws -> any PontLuminositeClavier {
        if let resolu { return try resolu.get() }
        let r = Self.resoudre()
        resolu = r
        return try r.get()
    }

    private static func resoudre() -> Result<any PontLuminositeClavier, ErreurRetroeclairage> {
        guard dlopen(cheminFramework, RTLD_LAZY) != nil else {
            return .failure(ErreurRetroeclairage(quoi: "CoreBrightness.framework introuvable"))
        }
        guard let classe = NSClassFromString(nomClasse) as? NSObject.Type else {
            return .failure(ErreurRetroeclairage(quoi: "CoreBrightness n'a pas de \(nomClasse)"))
        }
        let instance = classe.init()
        for nom in methodesObligatoires where !instance.responds(to: NSSelectorFromString(nom)) {
            return .failure(ErreurRetroeclairage(quoi: "\(nomClasse) ne connaît pas \(nom)"))
        }
        return .success(unsafeBitCast(instance, to: (any PontLuminositeClavier).self))
    }
}
