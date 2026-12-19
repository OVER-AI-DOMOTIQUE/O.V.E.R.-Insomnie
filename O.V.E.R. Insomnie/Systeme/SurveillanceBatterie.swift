import Foundation
import IOKit
import IOKit.ps

/// La batterie interne à un instant donné.
nonisolated struct EtatBatterie: Equatable, Sendable {
    /// 0…100.
    let pourcentage: Int
    /// Branché sur le secteur (en charge ou non).
    let surSecteur: Bool
}

/// Surveille la batterie par IOKit : macOS nous prévient à chaque changement
/// (pourcentage, branchement, débranchement) ; entre deux, rien ne tourne.
final class SurveillanceBatterie {
    /// Appelé sur le fil principal à chaque changement, et une fois au démarrage.
    var changement: ((EtatBatterie) -> Void)?

    private var source: CFRunLoopSource?
    private var dernier: EtatBatterie?

    /// La batterie interne, ou nil sur un Mac sans batterie.
    nonisolated static func lire() -> EtatBatterie? {
        guard let infos = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let liste = IOPSCopyPowerSourcesList(infos)?.takeRetainedValue() as? [CFTypeRef]
        else { return nil }
        for source in liste {
            guard let description = IOPSGetPowerSourceDescription(infos, source)?.takeUnretainedValue() as? [String: Any],
                  description[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let actuelle = description[kIOPSCurrentCapacityKey] as? Int,
                  let maximum = description[kIOPSMaxCapacityKey] as? Int, maximum > 0
            else { continue }
            let pourcentage = Int((Double(actuelle) / Double(maximum) * 100).rounded())
            let secteur = description[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
            return EtatBatterie(pourcentage: pourcentage, surSecteur: secteur)
        }
        return nil
    }

    func demarrer() {
        guard source == nil else { return }
        guard let etat = Self.lire() else {
            Historique.info("batterie : aucune batterie interne, arrêt sur batterie faible sans objet")
            return
        }
        let contexte = Unmanaged.passUnretained(self).toOpaque()
        guard let s = IOPSNotificationCreateRunLoopSource(Self.rappel, contexte)?.takeRetainedValue() else {
            Historique.erreur("batterie : IOPSNotificationCreateRunLoopSource a échoué, batterie non surveillée")
            return
        }
        source = s
        CFRunLoopAddSource(CFRunLoopGetMain(), s, .commonModes)
        Historique.info("batterie surveillée (\(etat.pourcentage) %, \(etat.surSecteur ? "sur secteur" : "sur batterie"))")
        transmettre(etat)
    }

    func arreter() {
        if let s = source {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), s, .commonModes)
            source = nil
        }
    }

    // MARK: Privé

    /// Appelée par IOKit sur la boucle principale (la source y est posée).
    private static let rappel: IOPowerSourceCallbackType = { contexte in
        guard let contexte else { return }
        let surveillance = Unmanaged<SurveillanceBatterie>.fromOpaque(contexte).takeUnretainedValue()
        MainActor.assumeIsolated {
            if let etat = SurveillanceBatterie.lire() { surveillance.transmettre(etat) }
        }
    }

    private func transmettre(_ etat: EtatBatterie) {
        guard etat != dernier else { return }
        dernier = etat
        changement?(etat)
    }
}
