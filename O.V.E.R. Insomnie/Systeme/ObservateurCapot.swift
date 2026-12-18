import Foundation
import IOKit

/// Surveille le capot : notification IOKit sur `IOPMrootDomain`, qui publie
/// `AppleClamshellState`. Le noyau nous réveille à chaque changement ; entre
/// deux, rien ne tourne. Un changement n'est transmis que s'il tient encore
/// une seconde plus tard (un capot qui rebondit ne déclenche rien).
final class ObservateurCapot {
    nonisolated static let delaiConfirmation: TimeInterval = 1
    nonisolated static let cleCapot = "AppleClamshellState"

    /// Appelé sur le fil principal après confirmation : vrai = fermé.
    var changement: ((Bool) -> Void)?

    /// Dernier état transmis, relu dans le registre quand c'est possible.
    var estFerme: Bool { Self.lireEtat() ?? dernierTransmis }

    private var dernierTransmis = false
    private var enAttente: Bool?
    private var minuteur: Timer?
    private var port: IONotificationPortRef?
    private var service: io_service_t = 0
    private var notification: io_object_t = 0

    /// Lecture directe du registre : vrai fermé, faux ouvert, nil sans capot
    /// (Mac de bureau) ou sans `IOPMrootDomain`.
    nonisolated static func lireEtat() -> Bool? {
        let s = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard s != 0 else { return nil }
        defer { IOObjectRelease(s) }
        guard let valeur = IORegistryEntryCreateCFProperty(s, cleCapot as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() else {
            return nil
        }
        return (valeur as? Bool) ?? (valeur as? NSNumber)?.boolValue
    }

    func demarrer() {
        guard port == nil else { return }
        dernierTransmis = Self.lireEtat() ?? false
        service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard service != 0 else {
            Historique.erreur("capot : IOPMrootDomain introuvable, capot non surveillé")
            return
        }
        guard let p = IONotificationPortCreate(kIOMainPortDefault) else {
            Historique.erreur("capot : IONotificationPortCreate a échoué")
            IOObjectRelease(service)
            service = 0
            return
        }
        port = p
        let source = IONotificationPortGetRunLoopSource(p).takeUnretainedValue()
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        let contexte = Unmanaged.passUnretained(self).toOpaque()
        let kr = IOServiceAddInterestNotification(p, service, kIOGeneralInterest, Self.rappel, contexte, &notification)
        guard kr == KERN_SUCCESS else {
            Historique.erreur("capot : IOServiceAddInterestNotification a échoué (\(kr))")
            arreter()
            return
        }
        Historique.info("capot surveillé (\(dernierTransmis ? "fermé" : "ouvert") au lancement)")
    }

    func arreter() {
        minuteur?.invalidate()
        minuteur = nil
        enAttente = nil
        if notification != 0 {
            IOObjectRelease(notification)
            notification = 0
        }
        if let p = port {
            let source = IONotificationPortGetRunLoopSource(p).takeUnretainedValue()
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            IONotificationPortDestroy(p)
            port = nil
        }
        if service != 0 {
            IOObjectRelease(service)
            service = 0
        }
    }

    // MARK: Privé

    /// Appelée par IOKit sur la boucle principale (la source y est posée).
    private static let rappel: IOServiceInterestCallback = { contexte, _, _, _ in
        guard let contexte else { return }
        let observateur = Unmanaged<ObservateurCapot>.fromOpaque(contexte).takeUnretainedValue()
        MainActor.assumeIsolated { observateur.message() }
    }

    /// N'importe quel message d'IOPMrootDomain : on relit le registre et on attend la confirmation.
    private func message() {
        guard let maintenant = Self.lireEtat() else { return }
        guard maintenant != dernierTransmis else {
            // Revenu à l'état déjà transmis : on oublie le changement en attente.
            if enAttente != nil {
                enAttente = nil
                minuteur?.invalidate()
                minuteur = nil
            }
            return
        }
        guard enAttente != maintenant else { return }
        enAttente = maintenant
        minuteur?.invalidate()
        let m = Timer(timeInterval: Self.delaiConfirmation, repeats: false) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in self.confirmer() }
        }
        RunLoop.main.add(m, forMode: .common)
        minuteur = m
    }

    private func confirmer() {
        minuteur = nil
        guard let candidat = enAttente else { return }
        enAttente = nil
        guard let maintenant = Self.lireEtat(), maintenant == candidat, maintenant != dernierTransmis else {
            Historique.info("capot : changement annulé en moins de \(Int(Self.delaiConfirmation)) s, ignoré")
            return
        }
        dernierTransmis = maintenant
        Historique.info("capot \(maintenant ? "fermé" : "ouvert")")
        changement?(maintenant)
    }
}
