import AppKit
import Foundation
import SwiftUI

/// App de barre des menus : l'élément est un NSStatusItem qui héberge du
/// SwiftUI, et la fenêtre des réglages est ouverte par l'app elle-même.
/// `App` exige malgré tout une scène, d'où la scène `Settings` vide.
@main
struct InsomnieApp: App {
    @NSApplicationDelegateAdaptor private var delegue: DelegueApplication

    var body: some Scene {
        Settings {
            EmptyView()
        }
    }
}

final class DelegueApplication: NSObject, NSApplicationDelegate {
    let notificateur: Notificateur
    let gestionnaire: GestionnaireSession
    let misesAJour: MisesAJour
    private var controleur: ControleurBarreMenus?
    private var reglages: FenetreReglages?
    private let capot = ObservateurCapot()
    private let batterie = SurveillanceBatterie()
    private var fermetureEnCours = false

    override init() {
        let n = Notificateur()
        notificateur = n
        let g = GestionnaireSession(notificateur: n)
        gestionnaire = g
        misesAJour = MisesAJour(gestionnaire: g, notificateur: n)
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Pas d'icône dans le Dock, même lancée depuis Xcode.
        NSApp.setActivationPolicy(.accessory)
        // L'icône des alertes et de la fenêtre de réglages, même si macOS
        // affiche encore une ancienne icône en cache pour l'app.
        if let icone = NSImage(named: "IconeOVER") { NSApp.applicationIconImage = icone }
        Historique.info("lancement de la version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?")")

        let fenetre = FenetreReglages { [gestionnaire, misesAJour] in
            AnyView(VueReglages(gestionnaire: gestionnaire, misesAJour: misesAJour))
        }
        reglages = fenetre
        controleur = ControleurBarreMenus(
            gestionnaire: gestionnaire,
            rappel: Rappel(notificateur: notificateur),
            misesAJour: misesAJour,
            ouvrirReglages: { [weak fenetre] in fenetre?.afficher() }
        )

        Task { @MainActor in
            // Le script de secours est réécrit à chaque lancement (mise à jour comprise).
            do {
                try gestionnaire.agent.installerScript()
            } catch {
                Historique.erreur("script de secours impossible à écrire : \(error.localizedDescription)")
            }
            _ = await InstallationDroits.verifierOuInstaller()
            await gestionnaire.reconcilier()
            // Le capot, une fois le journal remis en ordre : fermé pendant une
            // session, il éteint le clavier ; ouvert, il le rallume.
            capot.changement = { [gestionnaire] ferme in
                Task { @MainActor in await gestionnaire.capotChange(ferme: ferme) }
            }
            capot.demarrer()
            // La batterie : sur batterie et sous le seuil, fin de session et mise en veille.
            batterie.changement = { [gestionnaire] etat in
                Task { @MainActor in await gestionnaire.batterieChange(etat) }
            }
            batterie.demarrer()
            // Les mises à jour : une question à GitHub par jour, rien de plus.
            misesAJour.demarrer()
        }
    }

    /// Quitter termine toujours la session. La fermeture attend la fin ; une
    /// deuxième demande pendant ce temps est refusée plutôt que d'interrompre
    /// la remise en ordre. Si la fin n'a pas pu aller au bout sans agent pour
    /// réessayer, l'app reste ouverte pour finir le travail elle-même.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard !fermetureEnCours else { return .terminateCancel }
        fermetureEnCours = true
        Task { @MainActor in
            let resultat = await gestionnaire.terminer(raison: .quitter)
            switch resultat {
            case .retabli, .incomplet(agentArme: true):
                sender.reply(toApplicationShouldTerminate: true)
            case .verrouille, .incomplet(agentArme: false), .sessionGardee, .journalIllisible:
                Historique.erreur("fermeture reportée : remise en ordre encore en attente (\(resultat))")
                fermetureEnCours = false
                sender.reply(toApplicationShouldTerminate: false)
            }
        }
        return .terminateLater
    }
}
