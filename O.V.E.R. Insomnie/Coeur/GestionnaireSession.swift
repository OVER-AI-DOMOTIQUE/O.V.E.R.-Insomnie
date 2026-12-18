import Foundation
import Observation

nonisolated enum RaisonFin: String, Sendable {
    case minuteur
    case utilisateur
    case quitter
    case batterie
    case chaleur
    /// Une session précédente avait laissé des changements dans le journal.
    case secours
    /// Une session trouvée au lancement, mais l'agent de secours n'a pas pu
    /// être chargé : on la termine plutôt que de garder la veille sans filet.
    case agentIndisponible
    /// `pmset disablesleep 1` a échoué : le réglage a peut-être été appliqué,
    /// donc on défait à partir du journal comme une fin normale.
    case echecDemarrage
}

/// Ce que la fin a obtenu. Utile à « Quitter » : partir maintenant
/// abandonnerait-il quelque chose ?
nonisolated enum ResultatFin: Sendable, Equatable {
    /// Journal vide, Mac remis en ordre.
    case retabli
    /// Certaines entrées restent dans le journal ; `agentArme` dit si l'agent
    /// de secours est confirmé chargé pour réessayer.
    case incomplet(agentArme: Bool)
    /// Le verrou est resté pris : rien n'a été lu ni changé. Nouvel essai prévu.
    case verrouille
    /// session.json n'a pas pu être supprimé : nouvel essai prévu, ne pas quitter.
    case sessionGardee
    /// etat.json est illisible : rien n'est changé tant qu'une personne ne l'a pas réparé.
    case journalIllisible
}

nonisolated enum RefusOperation: Error, Sendable {
    case verrouOccupe(String)
    case journalIllisible(String)
}

/// Le seul objet qui décide : démarrer, prolonger, terminer, réconcilier.
///
/// Journal d'abord : chaque changement est écrit dans session.json ou
/// etat.json AVANT d'être fait, et défait en relisant etat.json sur le
/// disque, jamais de mémoire.
///
/// Une opération à la fois : chacune passe dans une file, sous le verrou
/// partagé avec le script de secours, et repart du journal tel qu'il est
/// sur le disque à ce moment-là. Une fin demandée pendant un démarrage ou
/// une prolongation gagne toujours.
@Observable
final class GestionnaireSession {
    private(set) var session: Session?
    private(set) var etat: EtatMachine
    var reglages: Reglages
    /// Temps restant à la minute (« 2 h 14 min »), pour le menu.
    private(set) var texteRestant = ""
    /// Compte à rebours à la seconde, pour la barre des menus.
    private(set) var texteCompteARebours = ""
    /// Dernière erreur à montrer dans le menu ; effacée au prochain succès.
    private(set) var derniereErreur: String?

    var estActive: Bool { session != nil }

    let chemins: Chemins
    let stockage: Stockage
    let agent: AgentSecours
    let notificateur: Notificateur
    private let verrou: VerrouRecuperation

    @ObservationIgnored private var minuteurEcheance: Timer?
    @ObservationIgnored private var minuteurCompte: Timer?
    @ObservationIgnored private var minuteurNouvelEssai: Timer?
    @ObservationIgnored private var comptePause = false
    /// Capot fermé : vérifie de temps en temps que le clavier reste éteint.
    @ObservationIgnored private var minuteurClavier: Timer?
    private let clavier = RetroeclairageClavier()
    /// Compte les demandes de fin. Démarrage et prolongation le notent et
    /// le comparent après chaque attente : une fin arrivée entre-temps gagne.
    @ObservationIgnored private(set) var ticketFin = 0
    @ObservationIgnored private(set) var quitterDemande = false
    /// Une fin qui n'a pas pu aller au bout ; réessayée, et les démarrages attendent.
    @ObservationIgnored private(set) var finEnAttente: RaisonFin?
    @ObservationIgnored private var queueFile: Task<Void, Never>?
    @ObservationIgnored private var corruptionAnnoncee: String?

    static let delaiVerrou: TimeInterval = 10
    static let delaiNouvelEssai: TimeInterval = 30

    init(chemins: Chemins = .standard, notificateur: Notificateur) {
        // Tout est préparé dans des constantes locales avant d'initialiser self.
        let stockage = Stockage(chemins: chemins)
        try? chemins.creerDossiers()

        var etatLu: EtatMachine?
        var erreurLecture: String?
        do {
            etatLu = try stockage.chargerEtat()
        } catch {
            erreurLecture = Self.messageJournalIllisible(error)
            Historique.erreur(erreurLecture ?? "")
        }

        let reglagesLus: Reglages
        if let lus = try? stockage.chargerReglages() {
            reglagesLus = lus
        } else {
            reglagesLus = Reglages()
            try? stockage.enregistrerReglages(reglagesLus)
        }

        self.chemins = chemins
        self.stockage = stockage
        self.agent = AgentSecours(chemins: chemins)
        self.notificateur = notificateur
        self.verrou = VerrouRecuperation(url: chemins.fichierVerrou)
        self.etat = etatLu ?? .propre
        self.derniereErreur = erreurLecture
        self.reglages = reglagesLus
    }

    func enregistrerReglages() {
        do {
            try stockage.enregistrerReglages(reglages)
        } catch {
            Historique.erreur("réglages impossibles à enregistrer : \(error.localizedDescription)")
        }
    }

    // MARK: File des opérations

    /// Lance `operation` après toutes les précédentes, verrou tenu et journal
    /// relu sur le disque. Ne lance rien du tout si le verrou reste pris ou si
    /// etat.json est illisible : rien n'est décidé ni changé sans verrou, et
    /// un journal illisible n'est jamais écrasé.
    private func exclusif<T: Sendable>(_ quoi: String, _ operation: @escaping @MainActor @Sendable () async -> T) async -> Result<T, RefusOperation> {
        let precedente = queueFile
        let tache = Task<Result<T, RefusOperation>, Never> { @MainActor in
            await precedente?.value
            let poignee: PoigneeVerrou
            do {
                poignee = try await self.verrou.prendre(delai: Self.delaiVerrou)
            } catch {
                self.echec("\(quoi) annulé, rien n'a changé : \(error.localizedDescription)")
                return .failure(.verrouOccupe(error.localizedDescription))
            }
            defer { poignee.liberer() }
            do {
                try self.rechargerJournal()
            } catch {
                self.refuserJournalIllisible(quoi, error)
                return .failure(.journalIllisible(error.localizedDescription))
            }
            return .success(await operation())
        }
        queueFile = Task { _ = await tache.value }
        return await tache.value
    }

    /// Le disque fait foi. Absent veut dire propre.
    private func rechargerJournal() throws {
        etat = try stockage.chargerEtat() ?? .propre
    }

    private func refuserJournalIllisible(_ quoi: String, _ erreur: Error) {
        let message = Self.messageJournalIllisible(erreur)
        echec("\(quoi) refusé, rien n'a changé : \(message)")
        if corruptionAnnoncee != erreur.localizedDescription {
            corruptionAnnoncee = erreur.localizedDescription
            notificateur.publier(titre: "Journal illisible", texte: message)
        }
    }

    private static func messageJournalIllisible(_ erreur: Error) -> String {
        "\(erreur.localizedDescription). L'app ne démarre, ne prolonge ni ne termine plus de session tant que le fichier n'est pas réparé ou déplacé : c'est la seule trace de ce qu'une exécution précédente a changé."
    }

    // MARK: Démarrer, prolonger, terminer

    /// Démarre une session de `duree` secondes (bornée à 30 jours).
    /// Ordre : session.json, etat.json, agent de secours, puis pmset.
    func demarrer(duree: TimeInterval) async {
        guard !quitterDemande else { return }
        guard finEnAttente == nil else {
            echec("démarrage refusé : la session précédente n'a pas fini de se terminer, nouvel essai en cours")
            return
        }
        if !(await GardeSommeil.droitsInstalles()) {
            guard await InstallationDroits.verifierOuInstaller() else {
                echec("démarrage impossible : les droits administrateur ne sont pas installés")
                return
            }
        }
        let ticket = ticketFin
        _ = await exclusif("démarrage") { await self.faireDemarrage(duree: duree, ticket: ticket) }
    }

    private func faireDemarrage(duree: TimeInterval, ticket: Int) async {
        guard session == nil else {
            Historique.info("démarrage ignoré : une session est déjà active")
            return
        }
        guard ticketFin == ticket, !quitterDemande else {
            Historique.info("démarrage abandonné : une fin a été demandée avant")
            return
        }
        let nouvelle = CalculsSession.nouvelleSession(maintenant: Date(), duree: duree, maximum: reglages.dureeMaximale)
        // Ce qui était sur le disque avant cet essai, relu sous le verrou :
        // une annulation remet exactement ça.
        let journalAvant = etat
        let sessionAvant = try? stockage.chargerSession()

        do {
            try stockage.enregistrerSession(nouvelle)
            try journaliser { $0.veilleDesactiveeParNous = true }
        } catch {
            echec("session impossible à écrire : \(error.localizedDescription)")
            annulerDemarrage(journal: journalAvant, session: sessionAvant)
            return
        }

        // L'agent est confirmé chargé avant de désactiver la veille : un
        // plantage à partir d'ici a déjà launchd qui surveille l'échéance.
        do {
            try await agent.armer()
        } catch {
            annulerDemarrage(journal: journalAvant, session: sessionAvant)
            echec("agent de secours impossible à charger : \(error.localizedDescription)")
            return
        }
        guard ticketFin == ticket else {
            annulerDemarrage(journal: journalAvant, session: sessionAvant)
            Historique.info("démarrage abandonné avant de désactiver la veille : fin demandée entre-temps")
            return
        }

        do {
            try await GardeSommeil.desactiverVeille(true)
        } catch {
            echec("veille impossible à désactiver : \(error.localizedDescription)")
            _ = await faireFin(raison: .echecDemarrage)
            return
        }
        guard ticketFin == ticket else {
            // La veille est désactivée et notée comme nôtre : la fin demandée
            // passe juste derrière et défait tout à partir du journal.
            Historique.info("démarrage abandonné après pmset : fin demandée entre-temps")
            return
        }

        session = nouvelle
        derniereErreur = nil
        Historique.info("session démarrée jusqu'à \(Self.iso(nouvelle.fin)) (\(Int(duree)) s demandées)")
        armerEcheance(nouvelle.fin)
        notificateur.demanderAutorisation()
    }

    func prolonger(de supplement: TimeInterval) async {
        guard session != nil else { return }
        let ticket = ticketFin
        _ = await exclusif("prolongation") { await self.faireProlongation(de: supplement, ticket: ticket) }
    }

    private func faireProlongation(de supplement: TimeInterval, ticket: Int) async {
        guard let actuelle = session, ticketFin == ticket else { return }
        let prolongee = CalculsSession.prolonger(actuelle, de: supplement, maintenant: Date(), maximum: reglages.dureeMaximale)
        // L'agent applique l'échéance écrite sur le disque : on vérifie qu'il
        // tourne avant de la repousser.
        do {
            try await agent.armer()
        } catch {
            echec("agent de secours non confirmé : \(error.localizedDescription)")
            return
        }
        guard ticketFin == ticket, session == actuelle else { return }
        do {
            try stockage.enregistrerSession(prolongee)
        } catch {
            echec("session impossible à écrire : \(error.localizedDescription)")
            return
        }
        session = prolongee
        derniereErreur = nil
        Historique.info("session prolongée de \(Int(supplement)) s, jusqu'à \(Self.iso(prolongee.fin))")
        armerEcheance(prolongee.fin)
    }

    /// Fin complète. Annule tout démarrage ou prolongation encore en attente.
    @discardableResult
    func terminer(raison: RaisonFin) async -> ResultatFin {
        ticketFin += 1
        if raison == .quitter { quitterDemande = true }
        minuteurNouvelEssai?.invalidate()
        minuteurNouvelEssai = nil
        let resultat: ResultatFin
        switch await exclusif("fin", { await self.faireFin(raison: raison) }) {
        case let .success(r): resultat = r
        case .failure(.verrouOccupe): resultat = .verrouille
        case .failure(.journalIllisible): resultat = .journalIllisible
        }
        switch resultat {
        case .retabli, .incomplet(agentArme: true):
            finEnAttente = nil
        case .verrouille:
            notificateur.publier(
                titre: "Session non terminée",
                texte: "Le verrou est pris par un autre programme : rien n'a changé. Nouvel essai dans \(Int(Self.delaiNouvelEssai)) s."
            )
            planifierNouvelEssai(raison)
        case .incomplet(agentArme: false), .sessionGardee:
            planifierNouvelEssai(raison)
        case .journalIllisible:
            // Pas de minuteur : un fichier abîmé ne se répare pas tout seul.
            finEnAttente = raison
            quitterDemande = false
        }
        return resultat
    }

    /// Supprime d'abord session.json (un plantage ici laisse « pas de
    /// session »), puis défait le journal relu sur le disque.
    private func faireFin(raison: RaisonFin) async -> ResultatFin {
        let avait = session != nil
        Historique.info("fin de session (\(raison.rawValue))")
        arreterMinuteurs()
        session = nil
        texteRestant = ""
        texteCompteARebours = ""
        var erreurSuppression: String?
        do {
            try stockage.supprimerSession()
        } catch {
            erreurSuppression = error.localizedDescription
            echec("session.json impossible à supprimer : \(error.localizedDescription)")
        }
        await restaurerTout()

        if etat.estSale || erreurSuppression != nil {
            // Le journal est la liste des choses à réessayer : quelqu'un doit la lire.
            var arme = true
            if etat.estSale {
                do {
                    try await agent.armer()
                } catch {
                    arme = false
                    echec("agent de secours non confirmé : \(error.localizedDescription)")
                }
            }
            if let erreurSuppression {
                notificateur.publier(
                    titre: "Remise en ordre incomplète",
                    texte: "session.json n'a pas pu être supprimé (\(erreurSuppression)). Nouvel essai dans \(Int(Self.delaiNouvelEssai)) s : ne quitte pas l'app."
                )
                planifierNouvelEssai(raison)
                return .sessionGardee
            }
            let detail = derniereErreur ?? "certains changements n'ont pas pu être défaits"
            let suite = arme ? "L'agent de secours réessaie chaque minute." : "Nouvel essai dans \(Int(Self.delaiNouvelEssai)) s : ne quitte pas l'app."
            notificateur.publier(titre: "Remise en ordre incomplète", texte: "\(detail). \(suite)")
            if !arme { planifierNouvelEssai(raison) }
            return .incomplet(agentArme: arme)
        }
        notificateur.publier(titre: Self.titreFin(raison, avait: avait), texte: texteFin(raison))
        return .retabli
    }

    private func planifierNouvelEssai(_ raison: RaisonFin) {
        finEnAttente = raison
        // L'app reste ouverte pour finir le travail : « quitter » ne tient plus.
        quitterDemande = false
        minuteurNouvelEssai?.invalidate()
        let m = Timer(timeInterval: Self.delaiNouvelEssai, repeats: false) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in
                guard let attente = self.finEnAttente else { return }
                Historique.info("nouvel essai de fin (\(attente.rawValue))")
                await self.terminer(raison: attente == .quitter ? .utilisateur : attente)
            }
        }
        RunLoop.main.add(m, forMode: .common)
        minuteurNouvelEssai = m
    }

    // MARK: Journal

    /// Écrit une modification du journal (d'abord sur le disque) et garde la
    /// copie en mémoire à jour. En cas d'erreur, l'appelant ne fait pas le changement.
    func journaliser(_ modification: (inout EtatMachine) -> Void) throws {
        var e = etat
        modification(&e)
        try stockage.enregistrerEtat(e)
        etat = e
    }

    /// Défait chaque entrée du journal relu sous le verrou. Une entrée qui
    /// échoue reste notée, pour la prochaine fin, réconciliation ou l'agent.
    private func restaurerTout() async {
        // Le clavier d'abord : si le capot est fermé, le Mac s'endort dès que
        // la veille revient, et il doit se réveiller avec la bonne luminosité.
        restaurerClavier()
        if etat.veilleDesactiveeParNous {
            do {
                try await GardeSommeil.desactiverVeille(false)
                try? journaliser { $0.veilleDesactiveeParNous = false }
                Historique.info("veille rétablie")
            } catch {
                echec("veille impossible à rétablir : \(error.localizedDescription)")
            }
        }
        if etat.economieActiveeParNous {
            do {
                try await GardeSommeil.economieEnergie(false)
                try? journaliser { $0.economieActiveeParNous = false }
                Historique.info("Économie d'énergie coupée")
            } catch {
                echec("Économie d'énergie impossible à couper : \(error.localizedDescription)")
            }
        }
        // Le reste des actions du capot (lot 6) et le gel des apps (lot 7) se défera ici.
    }

    // MARK: Réconciliation au lancement

    func reconcilier() async {
        _ = await exclusif("réconciliation") { await self.faireReconciliation() }
    }

    private func faireReconciliation() async {
        var surDisque: Session?
        do {
            surDisque = try stockage.chargerSession()
        } catch {
            Historique.erreur("session.json illisible (\(error.localizedDescription)) : considérée comme finie")
        }

        if let s = surDisque, !s.estExpiree(a: Date()) {
            // Session valide : agent d'abord, puis journal, puis veille.
            // Le moindre échec termine la session plutôt que de garder la
            // veille désactivée sans rien pour la rétablir.
            session = s
            do {
                try await agent.armer()
            } catch {
                echec("agent de secours impossible à charger pour la session trouvée : \(error.localizedDescription)")
                _ = await faireFin(raison: .agentIndisponible)
                return
            }
            if !etat.veilleDesactiveeParNous {
                do {
                    try journaliser { $0.veilleDesactiveeParNous = true }
                } catch {
                    echec("journal impossible à écrire : \(error.localizedDescription)")
                    _ = await faireFin(raison: .agentIndisponible)
                    return
                }
            }
            do {
                try await GardeSommeil.desactiverVeille(true)
                derniereErreur = nil
            } catch {
                echec("veille impossible à désactiver de nouveau : \(error.localizedDescription)")
                _ = await faireFin(raison: .agentIndisponible)
                return
            }
            Historique.info("réconciliation : session valide jusqu'à \(Self.iso(s.fin))")
            // Relancée capot fermé : le clavier reste (ou est remis) éteint ;
            // capot ouvert : une extinction restée dans le journal est défaite.
            if ObservateurCapot.lireEtat() == true {
                mettreCompteEnPause()
                if etat.luminositeClavierSauvee != nil {
                    surveillerClavier()
                } else if reglages.assombrirCapotFerme {
                    eteindreClavier()
                }
            } else {
                restaurerClavier()
            }
            armerEcheance(s.fin)
            return
        }

        if surDisque != nil {
            Historique.info("réconciliation : session expirée, remise en ordre")
            _ = await faireFin(raison: .minuteur)
        } else if etat.estSale {
            Historique.info("réconciliation : pas de session mais un journal non vide, remise en ordre")
            _ = await faireFin(raison: .secours)
        } else {
            Historique.info("réconciliation : aucune session, rien à rétablir")
        }

        // pmset indique SleepDisabled sans session : on le remet à 0.
        do {
            if try await GardeSommeil.veilleDesactivee(), session == nil {
                Historique.info("réconciliation : SleepDisabled sans session, veille rétablie")
                try await GardeSommeil.desactiverVeille(false)
            }
        } catch {
            Historique.erreur("réconciliation : vérification de la veille impossible : \(error.localizedDescription)")
        }
    }

    // MARK: Capot fermé (lot 6 : rétroéclairage du clavier)

    /// Appelé par l'observateur du capot, après confirmation.
    func capotChange(ferme: Bool) async {
        if ferme {
            _ = await exclusif("capot fermé") { await self.faireFermetureCapot() }
        } else {
            _ = await exclusif("capot ouvert") { await self.faireOuvertureCapot() }
        }
    }

    private func faireFermetureCapot() async {
        guard session != nil else {
            Historique.info("capot fermé : pas de session, rien à faire")
            return
        }
        if reglages.assombrirCapotFerme {
            eteindreClavier()
        } else {
            Historique.info("capot fermé : extinction du clavier désactivée dans les réglages")
        }
        mettreCompteEnPause()
    }

    private func faireOuvertureCapot() async {
        restaurerClavier()
        reprendreCompte()
    }

    /// Note la luminosité dans le journal, puis coupe le réglage automatique
    /// (le capteur de lumière, caché, croit qu'il fait nuit) et met le
    /// rétroéclairage à 0.
    private func eteindreClavier() {
        let lecture: LectureClavier
        do {
            guard let l = try clavier.lire() else {
                Historique.info("capot fermé : pas de clavier rétroéclairé, rien à éteindre")
                return
            }
            lecture = l
        } catch {
            Historique.erreur("capot fermé : rétroéclairage du clavier inaccessible (\(error.localizedDescription))")
            return
        }
        do {
            // Une sauvegarde plus ancienne, jamais défaite, est gardée : c'est la vraie valeur.
            try journaliser { e in
                if e.luminositeClavierSauvee == nil { e.luminositeClavierSauvee = lecture.luminosite }
                if e.reglageAutoClavierSauve == nil { e.reglageAutoClavierSauve = lecture.auto }
            }
        } catch {
            echec("journal impossible à écrire, clavier laissé allumé : \(error.localizedDescription)")
            return
        }
        if lecture.auto == true { clavier.reglerAuto(false) }
        do {
            try clavier.regler(0)
            Historique.info("clavier éteint (il était à \(Self.pourcent(lecture.luminosite)), réglage auto \(lecture.auto.map { $0 ? "oui" : "non" } ?? "inconnu"))")
        } catch {
            echec("clavier impossible à éteindre : \(error.localizedDescription)")
        }
        surveillerClavier()
    }

    /// Capot fermé, macOS peut rallumer le clavier (capteur de lumière,
    /// réveil de l'écran) : on vérifie toutes les 15 secondes.
    private func surveillerClavier() {
        minuteurClavier?.invalidate()
        let m = Timer(timeInterval: 15, repeats: true) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in self.verifierClavierEteint() }
        }
        m.tolerance = 3
        RunLoop.main.add(m, forMode: .common)
        minuteurClavier = m
    }

    private func arreterSurveillanceClavier() {
        minuteurClavier?.invalidate()
        minuteurClavier = nil
    }

    private func verifierClavierEteint() {
        guard etat.luminositeClavierSauvee != nil, ObservateurCapot.lireEtat() == true else {
            arreterSurveillanceClavier()
            return
        }
        guard let l = try? clavier.lire(), l.luminosite > 0.01 else { return }
        Historique.info("capot fermé : le clavier s'était rallumé (\(Self.pourcent(l.luminosite))), éteint de nouveau")
        if l.auto == true { clavier.reglerAuto(false) }
        try? clavier.regler(0)
    }

    /// Remet le rétroéclairage noté dans le journal, puis efface l'entrée.
    /// Un échec garde l'entrée pour la prochaine ouverture, fin ou réconciliation.
    private func restaurerClavier() {
        arreterSurveillanceClavier()
        guard let valeur = etat.luminositeClavierSauvee else { return }
        do {
            try clavier.regler(valeur)
        } catch {
            if !clavier.disponible {
                // Rien ne pourra jamais être rétabli sur ce Mac : l'entrée bloquerait le journal.
                try? journaliser { e in
                    e.luminositeClavierSauvee = nil
                    e.reglageAutoClavierSauve = nil
                }
                Historique.erreur("rétroéclairage du clavier introuvable, entrée retirée du journal : \(error.localizedDescription)")
            } else {
                echec("rétroéclairage du clavier impossible à rétablir : \(error.localizedDescription)")
            }
            return
        }
        if etat.reglageAutoClavierSauve == true { clavier.reglerAuto(true) }
        try? journaliser { e in
            e.luminositeClavierSauvee = nil
            e.reglageAutoClavierSauve = nil
        }
        Historique.info("clavier rallumé à \(Self.pourcent(valeur))")
    }

    private static func pourcent(_ valeur: Float) -> String {
        "\(Int((valeur * 100).rounded())) %"
    }

    // MARK: Compte à rebours

    /// Arrête le rafraîchissement à la seconde (capot fermé, lot 6).
    func mettreCompteEnPause() {
        comptePause = true
        minuteurCompte?.invalidate()
        minuteurCompte = nil
    }

    func reprendreCompte() {
        comptePause = false
        rafraichirCompte()
        armerCompte()
    }

    /// Chaque texte n'est réécrit que s'il change, pour ne pas réveiller
    /// l'interface chaque seconde pour rien.
    func rafraichirCompte() {
        guard let s = session else {
            texteRestant = ""
            texteCompteARebours = ""
            return
        }
        let restant = s.restant(a: Date())
        let minute = CalculsSession.texteRestant(restant)
        if texteRestant != minute { texteRestant = minute }
        let seconde = CalculsSession.texteCompteARebours(restant: restant, forme: s.forme)
        if texteCompteARebours != seconde { texteCompteARebours = seconde }
    }

    private func armerEcheance(_ fin: Date) {
        minuteurEcheance?.invalidate()
        let m = Timer(fire: fin, interval: 0, repeats: false) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in
                guard let s = self.session, s.estExpiree(a: Date()) else { return }
                await self.terminer(raison: .minuteur)
            }
        }
        m.tolerance = 1
        RunLoop.main.add(m, forMode: .common)
        minuteurEcheance = m
        rafraichirCompte()
        if !comptePause { armerCompte() }
    }

    /// Rafraîchissement à 1 Hz, calé sur les secondes pleines de l'horloge.
    private func armerCompte() {
        minuteurCompte?.invalidate()
        minuteurCompte = nil
        guard session != nil else { return }
        let premier = CalculsSession.prochaineSeconde(apres: Date())
        let m = Timer(fire: premier, interval: 1, repeats: true) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in self.rafraichirCompte() }
        }
        m.tolerance = 0.1
        RunLoop.main.add(m, forMode: .common)
        minuteurCompte = m
    }

    private func arreterMinuteurs() {
        minuteurEcheance?.invalidate()
        minuteurEcheance = nil
        minuteurCompte?.invalidate()
        minuteurCompte = nil
    }

    // MARK: Divers

    /// Remet exactement le journal et session.json lus sous le verrou.
    /// À ce stade, rien n'a touché au Mac.
    private func annulerDemarrage(journal avant: EtatMachine, session precedente: Session?) {
        do {
            try stockage.enregistrerEtat(avant)
            etat = avant
        } catch {
            echec("journal impossible à remettre après un démarrage raté : \(error.localizedDescription)")
        }
        do {
            if let precedente {
                try stockage.enregistrerSession(precedente)
            } else {
                try stockage.supprimerSession()
            }
        } catch {
            echec("session.json impossible à remettre après un démarrage raté : \(error.localizedDescription)")
        }
    }

    private func echec(_ message: String) {
        derniereErreur = message
        Historique.erreur(message)
    }

    private static func iso(_ date: Date) -> String {
        ISO8601DateFormatter().string(from: date)
    }

    private static func titreFin(_ raison: RaisonFin, avait: Bool) -> String {
        switch raison {
        case .secours: return "Veille rétablie"
        case .echecDemarrage: return "Session non démarrée"
        default: return avait ? "Session terminée" : "Mac remis en ordre"
        }
    }

    private func texteFin(_ raison: RaisonFin) -> String {
        switch raison {
        case .minuteur: return "Le temps est écoulé. La veille fonctionne de nouveau normalement."
        case .utilisateur: return "Session arrêtée. La veille fonctionne de nouveau normalement."
        case .quitter: return "O.V.E.R. Insomnie s'est fermée. La veille fonctionne de nouveau normalement."
        case .batterie: return "Batterie sous \(reglages.seuilFin) %. La veille fonctionne de nouveau normalement."
        case .chaleur: return "Le Mac est trop chaud. La veille fonctionne de nouveau normalement."
        case .secours: return "Une session précédente avait laissé des changements : tout est défait."
        case .agentIndisponible: return "L'agent de secours n'a pas pu être chargé pour la session trouvée : elle est terminée par sécurité."
        case .echecDemarrage: return "La veille n'a pas pu être désactivée : aucune session n'a démarré."
        }
    }
}
