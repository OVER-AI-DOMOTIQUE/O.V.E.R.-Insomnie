import AppKit
import Foundation
import Observation
import SwiftUI

/// Possède l'élément de la barre des menus et pilote chaque changement d'état.
///
/// Le bouton de la barre héberge une vue SwiftUI ; la longueur de l'élément
/// est écrite une fois par changement de mise en page, jamais à chaque image
/// (chaque écriture fait recalculer toute la barre par macOS). Pas de
/// fenêtre surgissante : l'élément est toute l'interface, plus un menu au
/// clic droit. Le clavier n'atteint jamais un champ de texte dans la barre :
/// un moniteur local envoie chiffres, Tab, Entrée, Échap et Effacer à la
/// pastille active pendant la saisie. La souris sélectionne une pastille
/// rien qu'en la survolant, et la molette monte ou baisse sa valeur.
final class ControleurBarreMenus: NSObject {
    let gestionnaire: GestionnaireSession
    let modele = ModeleBarreMenus()
    let rappel: Rappel
    let misesAJour: MisesAJour
    private let ouvrirReglages: () -> Void

    private let element: NSStatusItem
    private var hote: VueHote?
    private var largeurEcrite: CGFloat?

    private var moniteurClavier: Any?
    private var moniteurSourisLocal: Any?
    private var moniteurSourisGlobal: Any?
    private var moniteurMolette: Any?
    private var panneau: PanneauClavier?
    /// L'app qui avait le clavier avant l'ouverture des pastilles : on le lui rend ensuite.
    private var appPrecedente: NSRunningApplication?
    /// Vrai juste après une sélection (survol, clic, Tab, molette) : le
    /// prochain chiffre remplace la valeur au lieu de s'y ajouter.
    private var remplacer = false
    /// Position de chaque pastille dans l'élément, envoyée par la vue.
    private var cadres: [SaisieDuree.Champ: CGRect] = [:]
    /// Défilement fin du trackpad accumulé, jusqu'à un cran.
    private var cumulMolette: CGFloat = 0
    /// Une seule ligne de journal par ouverture quand le clavier arrive.
    private var clavierJournalise = false
    /// Rafraîchit à 1 Hz le compte à rebours projeté pendant un démarrage.
    private var ticProvisoire: Timer?
    /// Invalide les étapes de décalage en vol quand ouverture et fermeture se croisent.
    private var generationEtapes = 0
    /// Seule la dernière demande de démarrage ou de prolongation touche l'interface.
    private var generationDemarrage = 0
    /// La largeur vers laquelle va l'élément.
    private var largeurCible: CGFloat = 0
    private var droitsConnus = true

    static let nomSauvegarde = "over.insomnie.barre"

    init(gestionnaire: GestionnaireSession, rappel: Rappel, misesAJour: MisesAJour, ouvrirReglages: @escaping () -> Void) {
        self.gestionnaire = gestionnaire
        self.rappel = rappel
        self.misesAJour = misesAJour
        self.ouvrirReglages = ouvrirReglages
        Self.positionInitialeSiBesoin()
        element = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        element.autosaveName = Self.nomSauvegarde
        element.behavior = [.terminationOnRemoval]
        super.init()
        installerHote()
        observerGestionnaire()
        Task { @MainActor in droitsConnus = await GardeSommeil.droitsInstalles() }
    }

    // MARK: Élément de la barre

    /// Un nouvel élément s'ajoute à gauche des autres ; sur une barre chargée
    /// (écran à encoche), il finit caché. La première fois seulement, on le
    /// place près de la droite ; ensuite macOS garde l'endroit choisi.
    static func positionInitialeSiBesoin(defaults: UserDefaults = .standard) {
        let cle = "NSStatusItem Preferred Position \(nomSauvegarde)"
        guard defaults.object(forKey: cle) == nil else { return }
        defaults.set(40, forKey: cle)
    }

    private var bouton: NSStatusBarButton? { element.button }
    private var reduire: Bool { Mouvements.reduire }

    private func installerHote() {
        guard let bouton else { return }
        let racine = VueBarreMenus(
            modele: modele,
            gestionnaire: gestionnaire,
            toucherLogo: { [weak self] in self?.logoTouche() },
            toucherPastille: { [weak self] champ in self?.activer(champ) },
            toucherCompte: { [weak self] in self?.prolongationAuChoix() },
            maintenirFin: { [weak self] in self?.maintienTermine() },
            changementLargeur: { [weak self] largeur in self?.viserLargeur(largeur) },
            cadrePastille: { [weak self] champ, cadre in self?.cadres[champ] = cadre },
            toucherValider: { [weak self] in self?.boutonValiderTouche() }
        )
        let vue = VueHote(rootView: racine)
        vue.sizingOptions = [.intrinsicContentSize]
        vue.clicDroit = { [weak self] in self?.afficherMenu() }
        vue.survol = { [weak self] x in self?.survoler(x: x) }
        vue.translatesAutoresizingMaskIntoConstraints = true
        // La hauteur suit le bouton ; la largeur vient de la mise en page.
        vue.autoresizingMask = [.height]
        vue.frame = NSRect(x: 0, y: 0, width: 0, height: bouton.bounds.height)
        bouton.addSubview(vue)
        bouton.title = ""
        bouton.image = nil
        // SwiftUI gère les clics : la cellule ne doit pas dessiner de surbrillance.
        (bouton.cell as? NSButtonCell)?.highlightsBy = []
        hote = vue
        vue.frame.size.width = max(largeurCible, vue.fittingSize.width.rounded(.up), 24)
        viserLargeur(vue.fittingSize.width)
    }

    /// Écrit la longueur une fois par cible. L'hôte ne fait que grandir : le
    /// contenu qui s'en va a toujours la place de finir sa transition.
    private func viserLargeur(_ largeur: CGFloat) {
        let l = max(largeur.rounded(.up), 24)
        guard l != largeurCible else { return }
        largeurCible = l
        if let hote, hote.frame.width < l { hote.frame.size.width = l }
        if largeurEcrite != l {
            largeurEcrite = l
            element.length = l
        }
    }

    /// Retire les pastilles et se pose sur la mise en page que `arrivee()`
    /// donne au moment où la dernière pastille est partie.
    private func replier(arrivee: @escaping () -> ModeleBarreMenus.Phase) {
        modele.repliEnCours = true
        etagerPastilles(vers: 0) { [weak self] in
            guard let self else { return }
            // Hors animation : emplacements, erreur et phase changent en une
            // seule mise en page ; le compte à rebours a sa propre transition.
            self.modele.repliEnCours = false
            self.modele.emplacementsPresents = false
            self.modele.erreurDemarrage = nil
            self.modele.phase = arrivee()
        }
    }

    // MARK: Suivi du gestionnaire

    /// Une session peut démarrer ou finir sans l'interface (réconciliation,
    /// échéance, batterie) : la phase et le rappel suivent le gestionnaire.
    private func observerGestionnaire() {
        withObservationTracking {
            _ = gestionnaire.session
        } onChange: { [weak self] in
            guard let self else { return }
            Task { @MainActor in
                self.gestionnaireChange()
                self.observerGestionnaire()
            }
        }
    }

    private func gestionnaireChange() {
        rappel.caler(sur: gestionnaire.session?.fin)
        guard let suivante = Self.phase(active: gestionnaire.estActive, phase: modele.phase) else { return }
        switch suivante {
        case .repos, .enCours:
            arreterTicProvisoire()
            if !gestionnaire.texteCompteARebours.isEmpty {
                modele.compteProvisoire = nil
                modele.projection = nil
            }
            modele.phase = suivante
        case .saisie, .demarrage:
            modele.phase = suivante
        }
    }

    /// La phase qu'un changement côté gestionnaire impose, ou nil pour ne rien toucher.
    static func phase(active: Bool, phase: ModeleBarreMenus.Phase) -> ModeleBarreMenus.Phase? {
        switch (active, phase) {
        case (true, .repos), (true, .demarrage): return .enCours
        case (false, .enCours): return .repos
        case (false, .saisie(.prolongation)): return .saisie(.demarrage)
        case (true, .saisie(.demarrage)): return .saisie(.prolongation)
        default: return nil
        }
    }

    // MARK: Clics

    func logoTouche() {
        modele.rebondLogo += 1
        switch modele.phase {
        case .repos:
            ouvrir(mode: .demarrage)
        case let .saisie(mode):
            if modele.repliEnCours {
                // Une fermeture est en cours : le clic ramène les pastilles.
                ouvrir(mode: mode)
            } else if modele.saisie.total != nil {
                valider()
            } else {
                fermer()
            }
        case .demarrage:
            break
        case .enCours:
            prolongationAuChoix()
        }
    }

    // MARK: Ouvrir et fermer

    func ouvrir(mode: ModeleBarreMenus.Mode) {
        terminerRepliEnCours()
        modele.saisie = SaisieDuree()
        modele.champActif = .heures
        modele.focusVisible = false
        remplacer = false
        cumulMolette = 0
        arreterTicProvisoire()
        modele.compteProvisoire = nil
        modele.projection = nil
        modele.erreurDemarrage = nil
        // Mise en page d'abord, hors animation : les trois emplacements
        // arrivent d'un coup ; leur contenu apparaît ensuite en décalé.
        modele.phase = .saisie(mode)
        modele.emplacementsPresents = true
        etagerPastilles(vers: SaisieDuree.Champ.allCases.count)
        installerMoniteurs()
    }

    /// Une pastille en plein repli revient à sa place sur la courbe du repli.
    private func terminerRepliEnCours() {
        guard modele.repliEnCours else { return }
        withAnimation(Mouvements.repli(reduire: reduire)) {
            modele.repliEnCours = false
        }
    }

    /// Revient au repos, ou au compte à rebours si une session tourne.
    /// `rendreClavier` : faux quand un clic dans une autre app a fermé les
    /// pastilles (cette app prend déjà le clavier toute seule).
    func fermer(rendreClavier: Bool = true) {
        guard modele.phase.estSaisie else { return }
        retirerMoniteurs(rendreClavier: rendreClavier)
        withAnimation(Mouvements.base(reduire: reduire)) { modele.focusVisible = false }
        replier { [gestionnaire] in gestionnaire.estActive ? .enCours : .repos }
    }

    /// Avance `pastillesVisibles` vers `cible`, une pastille par décalage.
    private func etagerPastilles(vers cible: Int, puis fin: (() -> Void)? = nil) {
        generationEtapes += 1
        let reduire = self.reduire
        let generation = generationEtapes
        let actuel = modele.pastillesVisibles
        let etapes: [Int] = actuel < cible ? Array((actuel + 1)...cible) : Array((cible..<actuel).reversed())
        guard !etapes.isEmpty else {
            if cible == 0 {
                // Déjà repliées : un repli est en train de se poser, on attend qu'il finisse.
                DispatchQueue.main.asyncAfter(deadline: .now() + Mouvements.attenteRepli(reduire: reduire)) { [weak self] in
                    guard let self, self.generationEtapes == generation else { return }
                    fin?()
                }
            } else {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
                    guard let self, self.generationEtapes == generation else { return }
                    withAnimation(Mouvements.base(reduire: reduire)) { self.modele.focusVisible = true }
                }
                fin?()
            }
            return
        }
        let animation = cible == 0 ? Mouvements.repli(reduire: reduire) : Mouvements.deploiement(reduire: reduire)
        for (i, valeur) in etapes.enumerated() {
            let delai = Mouvements.delaiDecalage(indice: i, reduire: reduire)
            DispatchQueue.main.asyncAfter(deadline: .now() + delai) { [weak self] in
                guard let self, self.generationEtapes == generation else { return }
                withAnimation(animation) { self.modele.pastillesVisibles = valeur }
                guard i == etapes.count - 1 else { return }
                if cible > 0 {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
                        guard let self, self.generationEtapes == generation else { return }
                        withAnimation(Mouvements.base(reduire: reduire)) { self.modele.focusVisible = true }
                    }
                    fin?()
                } else {
                    // On attend la fin de la courbe de la dernière pastille avant de
                    // retirer les emplacements : rien de visible n'est arraché.
                    DispatchQueue.main.asyncAfter(deadline: .now() + Mouvements.attenteRepli(reduire: reduire)) { [weak self] in
                        guard let self, self.generationEtapes == generation else { return }
                        fin?()
                    }
                }
            }
        }
    }

    // MARK: Focus et saisie

    func activer(_ champ: SaisieDuree.Champ) {
        guard modele.phase.estSaisie else { return }
        remplacer = true
        guard champ != modele.champActif || !modele.focusVisible else { return }
        withAnimation(Mouvements.vif(reduire: reduire)) {
            modele.champActif = champ
            modele.focusVisible = true
        }
        modele.rebondFocus += 1
    }

    private func taper(_ chiffre: Int) {
        let champ = modele.champActif
        withAnimation(Mouvements.base(reduire: reduire)) {
            // Pastille tout juste sélectionnée : on écrit par-dessus, comme un texte sélectionné.
            if remplacer {
                remplacer = false
                modele.saisie[champ] = nil
            }
            if modele.saisie.ajouter(chiffre: chiffre, a: champ) {
                if !modele.saisie.accepteUnChiffre(dans: champ), champ != .minutes {
                    modele.champActif = champ.suivant
                    modele.rebondFocus += 1
                    remplacer = true
                }
            } else {
                modele.rebondRefus += 1
            }
        }
    }

    private func effacer() {
        let champ = modele.champActif
        if remplacer, modele.saisie[champ] != nil {
            // Pastille sélectionnée : Effacer la vide d'un coup.
            remplacer = false
            withAnimation(Mouvements.base(reduire: reduire)) { modele.saisie[champ] = nil }
            return
        }
        remplacer = false
        withAnimation(Mouvements.base(reduire: reduire)) {
            if !modele.saisie.effacer(champ), champ != .jours {
                modele.champActif = champ.precedent
                modele.rebondFocus += 1
            }
        }
    }

    // MARK: Valider

    /// Le bouton ✓ à droite des pastilles.
    func boutonValiderTouche() {
        guard modele.phase.estSaisie, !modele.repliEnCours else { return }
        modele.rebondValider += 1
        valider()
    }

    /// Entrée : démarre ou prolonge avec la durée tapée ; sans rien taper,
    /// démarre la durée par défaut, ou tremble en prolongation.
    func valider() {
        guard case let .saisie(mode) = modele.phase, panneau != nil else { return }
        switch ModeleBarreMenus.action(mode: mode, tape: modele.saisie.total, parDefaut: gestionnaire.reglages.dureeParDefaut) {
        case let .lancer(duree):
            Historique.info("validation : \(Int(duree / 60)) min (\(mode == .demarrage ? "démarrage" : "prolongation"))")
            lancer(mode: mode, duree: duree)
        case .refuser:
            Historique.info("validation refusée : aucune durée tapée")
            modele.rebondRefus += 1
        }
    }

    private func lancer(mode: ModeleBarreMenus.Mode, duree: TimeInterval) {
        retirerMoniteurs()
        generationDemarrage += 1
        let generation = generationDemarrage
        let maintenant = Date()
        if mode == .prolongation, let s = gestionnaire.session {
            let prevue = CalculsSession.prolonger(s, de: duree, maintenant: maintenant, maximum: gestionnaire.reglages.dureeMaximale)
            modele.projection = nil
            modele.compteProvisoire = CalculsSession.texteCompteARebours(restant: prevue.restant(a: maintenant), forme: prevue.forme)
        } else {
            // Pas encore de session : on affiche dès maintenant le compte à
            // rebours qu'elle aura, et il avance pendant que le gestionnaire travaille.
            let projection = ModeleBarreMenus.projeter(maintenant: maintenant, duree: duree, maximum: gestionnaire.reglages.dureeMaximale)
            modele.projection = projection
            modele.compteProvisoire = projection.compte(a: maintenant)
        }
        modele.phase = (mode == .prolongation && gestionnaire.estActive) ? .enCours : .demarrage
        if modele.phase == .demarrage { armerTicProvisoire() } else { arreterTicProvisoire() }
        withAnimation(Mouvements.base(reduire: reduire)) { modele.focusVisible = false }
        replier { [modele] in modele.phase }

        Task { @MainActor in
            switch mode {
            case .demarrage: await gestionnaire.demarrer(duree: duree)
            case .prolongation: await gestionnaire.prolonger(de: duree)
            }
            guard generation == generationDemarrage else { return }
            arreterTicProvisoire()
            modele.compteProvisoire = nil
            modele.projection = nil
            if gestionnaire.estActive {
                if modele.phase == .demarrage { modele.phase = .enCours }
            } else if modele.phase == .demarrage {
                // Démarrage refusé : les pastilles reviennent avec la valeur, et on le dit.
                rouvrirApresEchec()
            }
        }
    }

    /// Les pastilles reviennent d'un coup, sans décalage : le refus peut
    /// arriver pendant le repli, et rejouer l'ouverture par-dessus clignoterait.
    private func rouvrirApresEchec() {
        let garde = modele.saisie
        generationEtapes += 1
        terminerRepliEnCours()
        modele.phase = .saisie(.demarrage)
        modele.emplacementsPresents = true
        modele.erreurDemarrage = ModeleBarreMenus.texteEchec
        withAnimation(Mouvements.base(reduire: reduire)) {
            modele.saisie = garde
            modele.pastillesVisibles = SaisieDuree.Champ.allCases.count
            modele.focusVisible = true
        }
        installerMoniteurs()
    }

    // MARK: Compte à rebours projeté

    private func armerTicProvisoire() {
        arreterTicProvisoire()
        let premier = CalculsSession.prochaineSeconde(apres: Date())
        let m = Timer(fire: premier, interval: 1, repeats: true) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in self.rafraichirProvisoire() }
        }
        m.tolerance = 0.1
        RunLoop.main.add(m, forMode: .common)
        ticProvisoire = m
    }

    private func arreterTicProvisoire() {
        ticProvisoire?.invalidate()
        ticProvisoire = nil
    }

    private func rafraichirProvisoire() {
        guard modele.phase == .demarrage, let projection = modele.projection else {
            arreterTicProvisoire()
            return
        }
        modele.compteProvisoire = projection.compte(a: Date())
    }

    // MARK: Actions de session

    func maintienTermine() {
        guard gestionnaire.estActive else { return }
        Task { @MainActor in await gestionnaire.terminer(raison: .utilisateur) }
    }

    /// Clic sur le logo ou le compte à rebours pendant une session : les
    /// pastilles rouvrent, cette fois pour prolonger.
    func prolongationAuChoix() {
        guard gestionnaire.estActive else { return }
        ouvrir(mode: .prolongation)
    }

    // MARK: Menu du clic droit

    private func afficherMenu() {
        guard let bouton else { return }
        let menu = MenuClicDroit.menu(
            MenuClicDroit.elements(
                enCours: gestionnaire.estActive,
                veilleTenue: gestionnaire.etat.veilleDesactiveeParNous,
                restant: gestionnaire.texteRestant,
                fin: gestionnaire.session?.fin,
                droits: droitsConnus,
                erreur: gestionnaire.derniereErreur,
                miseAJour: ligneMiseAJour
            ),
            cible: self,
            miseAJour: #selector(menuMiseAJour),
            reglages: #selector(menuReglages),
            quitter: #selector(menuQuitter)
        )
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: bouton.bounds.height + 4), in: bouton)
        // Rafraîchi pour la prochaine ouverture : un menu ouvert bloque le fil principal.
        Task { @MainActor in droitsConnus = await GardeSommeil.droitsInstalles() }
    }

    private var ligneMiseAJour: MenuClicDroit.LigneMiseAJour {
        guard let v = misesAJour.versionDisponible else { return .rechercher }
        if misesAJour.occupe { return .enCours(v.numero.description) }
        if misesAJour.installerApresSession, gestionnaire.estActive { return .apresSession(v.numero.description) }
        return .installer(v.numero.description)
    }

    @objc private func menuMiseAJour() {
        if modele.phase.estSaisie {
            retirerMoniteurs(rendreClavier: false)
            withAnimation(Mouvements.base(reduire: reduire)) { modele.focusVisible = false }
            replier { [gestionnaire] in gestionnaire.estActive ? .enCours : .repos }
        }
        // Après la fermeture du menu : une alerte ouverte pendant le menu le bloquerait.
        Task { @MainActor [misesAJour] in await misesAJour.actionUtilisateur() }
    }

    @objc private func menuQuitter() {
        NSApplication.shared.terminate(nil)
    }

    @objc private func menuReglages() {
        if modele.phase.estSaisie {
            retirerMoniteurs(rendreClavier: false)
            withAnimation(Mouvements.base(reduire: reduire)) { modele.focusVisible = false }
            replier { [gestionnaire] in gestionnaire.estActive ? .enCours : .repos }
        }
        ouvrirReglages()
    }

    // MARK: Moniteurs d'évènements

    private func installerMoniteurs() {
        // Une réouverture (démarrage refusé) garde l'app à qui rendre le clavier.
        let garde = appPrecedente
        retirerMoniteurs(rendreClavier: false)
        appPrecedente = garde
        clavierJournalise = false
        let p = PanneauClavier()
        if let bouton { p.placer(sur: bouton) }
        prendreClavier()
        p.makeKeyAndOrderFront(nil)
        panneau = p
        moniteurClavier = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] evenement in
            let consomme = MainActor.assumeIsolated { self?.gererTouche(evenement) ?? false }
            return consomme ? nil : evenement
        }
        moniteurSourisLocal = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] evenement in
            MainActor.assumeIsolated { self?.gererSourisLocale(fenetre: evenement.window) }
            return evenement
        }
        moniteurSourisGlobal = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in self.fermer(rendreClavier: false) }
        }
        // La molette arrive à la fenêtre sous la souris, même quand l'app
        // n'est pas au premier plan : un moniteur local suffit.
        moniteurMolette = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] evenement in
            let consomme = MainActor.assumeIsolated { self?.gererMolette(evenement) ?? false }
            return consomme ? nil : evenement
        }
        // Une ligne au journal pour vérifier que le clavier est bien pris.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self, weak p] in
            guard let self, let p, self.panneau === p else { return }
            Historique.info("pastilles ouvertes : app au premier plan \(NSApp.isActive ? "oui" : "non"), panneau clavier \(p.isKeyWindow ? "oui" : "non")")
        }
    }

    /// Fait passer l'app au premier plan le temps de la saisie.
    ///
    /// Le panneau sans activation de l'Insomnia d'origine (façon Spotlight) ne reçoit
    /// pas toujours le clavier sur ce Mac (macOS 15) : on active donc l'app,
    /// ce que macOS accepte puisque l'utilisateur vient de cliquer sur son
    /// élément. Contrepartie : la fenêtre de devant perd le focus quelques
    /// secondes ; il lui est rendu à la fermeture.
    private func prendreClavier() {
        guard !NSApp.isActive else { return }
        let devant = NSWorkspace.shared.frontmostApplication
        if let devant, devant != NSRunningApplication.current { appPrecedente = devant }
        NSApp.activate()
    }

    /// Rend le clavier à l'app qui l'avait avant les pastilles.
    private func rendreClavierAuPrecedent() {
        guard let precedente = appPrecedente else { return }
        appPrecedente = nil
        guard NSApp.isActive, !precedente.isTerminated else { return }
        NSApp.yieldActivation(to: precedente)
        precedente.activate(from: NSRunningApplication.current, options: [])
    }

    private func retirerMoniteurs(rendreClavier: Bool = true) {
        if let m = moniteurClavier { NSEvent.removeMonitor(m) }
        if let m = moniteurSourisLocal { NSEvent.removeMonitor(m) }
        if let m = moniteurSourisGlobal { NSEvent.removeMonitor(m) }
        if let m = moniteurMolette { NSEvent.removeMonitor(m) }
        moniteurClavier = nil
        moniteurSourisLocal = nil
        moniteurSourisGlobal = nil
        moniteurMolette = nil
        let avaitPanneau = panneau != nil
        panneau?.orderOut(nil)
        panneau = nil
        if rendreClavier, avaitPanneau {
            rendreClavierAuPrecedent()
        } else if !rendreClavier {
            appPrecedente = nil
        }
    }

    // MARK: Survol et molette

    /// Les pastilles sont toutes là et immobiles : survol et molette ont un sens.
    private var pastillesPretes: Bool {
        modele.phase.estSaisie && !modele.repliEnCours && modele.pastillesVisibles == SaisieDuree.Champ.allCases.count
    }

    /// La pastille sous l'abscisse `x` (repère de l'élément), s'il y en a une.
    private func champ(sous x: CGFloat) -> SaisieDuree.Champ? {
        SaisieDuree.Champ.allCases.first { champ in
            guard let cadre = cadres[champ] else { return false }
            return x >= cadre.minX - 2 && x <= cadre.maxX + 2
        }
    }

    /// La souris passe sur une pastille : elle est sélectionnée, sans clic.
    func survoler(x: CGFloat) {
        guard pastillesPretes, let champ = champ(sous: x), champ != modele.champActif else { return }
        activer(champ)
    }

    /// Vrai quand l'évènement a été consommé.
    private func gererMolette(_ evenement: NSEvent) -> Bool {
        guard modele.phase.estSaisie, let fenetre = bouton?.window, evenement.window === fenetre else { return false }
        guard pastillesPretes else { return true }
        // L'élan du trackpad après avoir levé les doigts : ignoré, sinon la valeur s'emballe.
        if !evenement.momentumPhase.isEmpty { return true }
        if evenement.phase == .began { cumulMolette = 0 }
        // La pastille sous la souris est celle qu'on règle.
        if let hote, let champ = champ(sous: hote.convert(evenement.locationInWindow, from: nil).x) {
            if champ != modele.champActif { activer(champ) }
        }
        let horizontal = abs(evenement.scrollingDeltaX) > abs(evenement.scrollingDeltaY)
        if horizontal { return true }
        // Sens physique : vers le haut (molette poussée, doigts qui montent) = plus,
        // que le défilement naturel soit activé ou non.
        let dy: CGFloat = evenement.isDirectionInvertedFromDevice ? -evenement.scrollingDeltaY : evenement.scrollingDeltaY
        var sens = 0
        if evenement.hasPreciseScrollingDeltas {
            // Trackpad ou souris Apple : un cran tous les 12 points.
            let seuil: CGFloat = 12
            cumulMolette += dy
            if abs(cumulMolette) >= seuil {
                sens = cumulMolette > 0 ? 1 : -1
                cumulMolette = 0
            }
        } else if dy != 0 {
            // Molette classique : un cran par évènement.
            sens = dy > 0 ? 1 : -1
        }
        if sens != 0 { defiler(sens) }
        return true
    }

    private func defiler(_ sens: Int) {
        let champ = modele.champActif
        remplacer = true
        withAnimation(Mouvements.vif(reduire: reduire)) {
            modele.focusVisible = true
            if !modele.saisie.faireDefiler(sens, dans: champ) {
                modele.rebondRefus += 1
            }
        }
    }

    /// Un clic dans l'app ailleurs que sur l'élément ferme les pastilles.
    private func gererSourisLocale(fenetre: NSWindow?) {
        guard modele.phase.estSaisie else { return }
        if let f = fenetre, f === bouton?.window || f === panneau { return }
        // Clic dans une autre fenêtre de l'app (les réglages) : elle garde le clavier.
        fermer(rendreClavier: false)
    }

    /// Vrai quand la touche a été consommée.
    private func gererTouche(_ evenement: NSEvent) -> Bool {
        guard modele.phase.estSaisie else { return false }
        if !clavierJournalise {
            clavierJournalise = true
            Historique.info("clavier reçu par les pastilles")
        }
        let modificateurs = evenement.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if modificateurs.contains(.command) || modificateurs.contains(.control) || modificateurs.contains(.option) {
            return false
        }
        switch evenement.keyCode {
        case 53: // Échap
            fermer()
            return true
        case 36, 76: // Entrée, Entrée du pavé numérique
            valider()
            return true
        case 48: // Tab
            activer(modificateurs.contains(.shift) ? modele.champActif.precedent : modele.champActif.suivant)
            return true
        case 51, 117: // Effacer, Supprimer
            effacer()
            return true
        case 123: // flèche gauche
            activer(modele.champActif.precedent)
            return true
        case 124: // flèche droite
            activer(modele.champActif.suivant)
            return true
        default:
            break
        }
        guard let caracteres = evenement.charactersIgnoringModifiers, caracteres.count == 1, let c = caracteres.first else {
            return false
        }
        if c.isASCII, let chiffre = c.wholeNumberValue {
            taper(chiffre)
            return true
        }
        switch c.lowercased() {
        case "j": activer(.jours); return true
        case "h": activer(.heures); return true
        case "m": activer(.minutes); return true
        default:
            // On avale les autres touches imprimables : rien ne bipe pendant la saisie.
            return c.isLetter || c.isPunctuation || c == " "
        }
    }
}

/// L'hôte SwiftUI couvre le bouton de la barre : le clic droit (ou
/// Ctrl-clic) est donc attrapé ici plutôt que sur le bouton.
final class VueHote: NSHostingView<VueBarreMenus> {
    var clicDroit: (() -> Void)?
    /// Abscisse de la souris dans l'élément, à chaque mouvement au-dessus de lui.
    var survol: ((CGFloat) -> Void)?
    private var zoneSuivi: NSTrackingArea?
    private let suivi = SuiviSurvol()

    /// Une zone de suivi « toujours active » : le survol marche même quand
    /// l'app n'est pas au premier plan, ce que le survol de SwiftUI ne promet pas.
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        guard zoneSuivi == nil else { return }
        suivi.deplacement = { [weak self] evenement in
            guard let self else { return }
            self.survol?(self.convert(evenement.locationInWindow, from: nil).x)
        }
        let zone = NSTrackingArea(
            rect: .zero,
            options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: suivi,
            userInfo: nil
        )
        addTrackingArea(zone)
        zoneSuivi = zone
    }

    override func rightMouseDown(with event: NSEvent) {
        clicDroit?()
    }

    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control) {
            clicDroit?()
            return
        }
        super.mouseDown(with: event)
    }
}

/// Reçoit les mouvements de la zone de suivi de `VueHote`, à part des
/// zones que SwiftUI gère lui-même dans l'hôte.
final class SuiviSurvol: NSResponder {
    var deplacement: ((NSEvent) -> Void)?

    override func mouseEntered(with event: NSEvent) { deplacement?(event) }
    override func mouseMoved(with event: NSEvent) { deplacement?(event) }
    override func mouseExited(with event: NSEvent) {}
}
