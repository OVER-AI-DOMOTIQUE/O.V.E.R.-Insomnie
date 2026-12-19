import AppKit
import CryptoKit
import Foundation
import Observation

/// Un numéro de version : « 0.2 », « v1.0.3 ». « 0.2 » et « 0.2.0 » sont égaux.
nonisolated struct NumeroVersion: Comparable, CustomStringConvertible, Sendable {
    let parties: [Int]

    init?(_ texte: String) {
        var t = texte.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.first == "v" || t.first == "V" { t.removeFirst() }
        let morceaux = t.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...4).contains(morceaux.count) else { return nil }
        var p: [Int] = []
        for m in morceaux {
            guard let n = Int(m), n >= 0 else { return nil }
            p.append(n)
        }
        parties = p
    }

    var description: String { parties.map(String.init).joined(separator: ".") }

    private static func comparer(_ a: NumeroVersion, _ b: NumeroVersion) -> Int {
        for k in 0..<max(a.parties.count, b.parties.count) {
            let x = k < a.parties.count ? a.parties[k] : 0
            let y = k < b.parties.count ? b.parties[k] : 0
            if x != y { return x < y ? -1 : 1 }
        }
        return 0
    }

    static func == (a: NumeroVersion, b: NumeroVersion) -> Bool { comparer(a, b) == 0 }
    static func < (a: NumeroVersion, b: NumeroVersion) -> Bool { comparer(a, b) < 0 }

    /// La version de l'app qui tourne.
    static var actuelle: NumeroVersion {
        NumeroVersion(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "") ?? NumeroVersion("0")!
    }
}

/// La dernière release publiée sur GitHub.
nonisolated struct VersionPubliee: Equatable, Sendable {
    let numero: NumeroVersion
    let notes: String
    let page: URL
    let dmg: URL
    let nomDMG: String
    let tailleDMG: Int
    let empreinte: URL?
}

nonisolated struct ErreurMiseAJour: Error, LocalizedError, Sendable {
    let quoi: String
    var errorDescription: String? { quoi }
}

nonisolated enum EtatMiseAJour: Equatable, Sendable {
    case inconnu
    case verification
    case aJour(Date)
    case disponible(VersionPubliee)
    case telechargement(VersionPubliee)
    case installation(VersionPubliee)
    case echec(String)
}

/// Mises à jour par GitHub : une fois par jour, l'app lit la dernière release
/// du dépôt. Quand une version plus récente existe, elle la propose ;
/// l'utilisateur clique, l'app télécharge le DMG, vérifie son empreinte, la
/// signature Developer ID d'O.V.E.R. et la notarisation d'Apple, puis se
/// remplace et se relance. Jamais pendant une session.
@Observable
final class MisesAJour {
    nonisolated static let depot = "OVER-AI-DOMOTIQUE/O.V.E.R.-Insomnie"
    /// L'équipe Apple qui signe O.V.E.R. Insomnie : une autre signature est refusée.
    nonisolated static let equipe = "75BTAGQ27G"
    nonisolated static let intervalle: TimeInterval = 24 * 3600

    private enum Cles {
        static let derniereVerification = "MiseAJour.derniereVerification"
        static let versionAnnoncee = "MiseAJour.versionAnnoncee"
    }

    private(set) var etat: EtatMiseAJour = .inconnu
    /// L'utilisateur a choisi « à la fin de la session ».
    private(set) var installerApresSession = false

    private let gestionnaire: GestionnaireSession
    private let notificateur: Notificateur
    private let defaults = UserDefaults.standard
    @ObservationIgnored private var minuteur: Timer?

    init(gestionnaire: GestionnaireSession, notificateur: Notificateur) {
        self.gestionnaire = gestionnaire
        self.notificateur = notificateur
        if let date = defaults.object(forKey: Cles.derniereVerification) as? Date {
            etat = .aJour(date)
        }
    }

    var versionDisponible: VersionPubliee? {
        switch etat {
        case .disponible(let v), .telechargement(let v), .installation(let v): return v
        default: return nil
        }
    }

    var occupe: Bool {
        switch etat {
        case .verification, .telechargement, .installation: return true
        default: return false
        }
    }

    // MARK: Vérification

    /// Première vérification 20 s après le lancement, puis un coup d'œil par
    /// heure : on ne demande à GitHub que si 24 h se sont écoulées.
    func demarrer() {
        gestionnaire.apresFinDeSession = { [weak self] raison in
            guard let self, self.installerApresSession else { return }
            // Seulement après une fin ordinaire (minuteur ou bouton d'arrêt) : pas
            // pendant une mise en veille pour batterie faible, ni quand on quitte.
            guard raison == .minuteur || raison == .utilisateur else { return }
            Task { @MainActor in await self.telechargerEtInstaller() }
        }
        let m = Timer(timeInterval: 3600, repeats: true) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in await self.verifierSiDu() }
        }
        m.tolerance = 300
        RunLoop.main.add(m, forMode: .common)
        minuteur = m
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(20))
            await self?.verifierSiDu()
        }
    }

    func verifierSiDu() async {
        guard gestionnaire.reglages.misesAJourAuto else { return }
        if let derniere = defaults.object(forKey: Cles.derniereVerification) as? Date,
           Date().timeIntervalSince(derniere) < Self.intervalle {
            return
        }
        await verifier(manuel: false)
    }

    /// Demande la dernière release à GitHub. Hors demande de l'utilisateur, une
    /// erreur (pas de réseau) reste discrète : seulement dans le journal.
    @discardableResult
    func verifier(manuel: Bool) async -> EtatMiseAJour {
        guard !occupe else { return etat }
        let avant = etat
        etat = .verification
        do {
            let publiee = try await Self.derniereVersion()
            let maintenant = Date()
            defaults.set(maintenant, forKey: Cles.derniereVerification)
            let actuelle = NumeroVersion.actuelle
            if let publiee, publiee.numero > actuelle {
                etat = .disponible(publiee)
                Historique.info("mise à jour : la \(publiee.numero) est disponible (installée : \(actuelle))")
                if !manuel, defaults.string(forKey: Cles.versionAnnoncee) != publiee.numero.description {
                    defaults.set(publiee.numero.description, forKey: Cles.versionAnnoncee)
                    notificateur.publier(
                        titre: "O.V.E.R. Insomnie \(publiee.numero) est disponible",
                        texte: "Clic droit sur l'œil › Installer la version \(publiee.numero)."
                    )
                }
            } else {
                etat = .aJour(maintenant)
                Historique.info("mise à jour : la \(actuelle) est la dernière version")
            }
        } catch {
            Historique.erreur("mise à jour : vérification impossible (\(error.localizedDescription))")
            etat = manuel ? .echec("Vérification impossible : \(error.localizedDescription)") : avant
        }
        return etat
    }

    // MARK: Actions de l'interface

    /// Le clic dans le menu ou les réglages.
    func actionUtilisateur() async {
        if let v = versionDisponible {
            if !occupe { proposerInstallation(v) }
            return
        }
        let resultat = await verifier(manuel: true)
        switch resultat {
        case .disponible(let v):
            proposerInstallation(v)
        case .aJour:
            Self.alerte(
                titre: "O.V.E.R. Insomnie est à jour",
                texte: "Tu as la dernière version, la \(NumeroVersion.actuelle).",
                boutons: ["OK"]
            )
        case .echec(let message):
            Self.alerte(titre: "Mise à jour", texte: message, boutons: ["OK"])
        default:
            break
        }
    }

    func proposerInstallation(_ v: VersionPubliee) {
        let notes = Self.resume(v.notes)
        let base = "Tu as la \(NumeroVersion.actuelle)." + (notes.isEmpty ? "" : "\n\n\(notes)")
        if gestionnaire.estActive {
            let choix = Self.alerte(
                titre: "Installer O.V.E.R. Insomnie \(v.numero) ?",
                texte: base + "\n\nUne session est en cours : la mise à jour peut s'installer à sa fin, puis l'app se relancera.",
                boutons: ["Installer à la fin de la session", "Plus tard", "Voir les nouveautés"]
            )
            switch choix {
            case .alertFirstButtonReturn:
                installerApresSession = true
                Historique.info("mise à jour : la \(v.numero) s'installera à la fin de la session")
            case .alertThirdButtonReturn:
                NSWorkspace.shared.open(v.page)
            default:
                break
            }
            return
        }
        let choix = Self.alerte(
            titre: "Installer O.V.E.R. Insomnie \(v.numero) ?",
            texte: base + "\n\nL'app se ferme puis se rouvre toute seule. Tes réglages et les droits administrateur sont gardés.",
            boutons: ["Installer et relancer", "Plus tard", "Voir les nouveautés"]
        )
        switch choix {
        case .alertFirstButtonReturn:
            Task { @MainActor in await self.telechargerEtInstaller() }
        case .alertThirdButtonReturn:
            NSWorkspace.shared.open(v.page)
        default:
            break
        }
    }

    // MARK: Installation

    private var dossierTravail: URL {
        gestionnaire.chemins.supportApp.appendingPathComponent("MisesAJour", isDirectory: true)
    }

    func telechargerEtInstaller() async {
        guard let v = versionDisponible, !occupe else { return }
        guard !gestionnaire.estActive else {
            installerApresSession = true
            return
        }
        installerApresSession = false
        etat = .telechargement(v)
        let dossier = dossierTravail
        do {
            try? FileManager.default.removeItem(at: dossier)
            try FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
            let dmg = try await Self.telecharger(v, dans: dossier)
            Historique.info("mise à jour : \(v.nomDMG) téléchargé, empreinte vérifiée")

            let cible = Bundle.main.bundleURL
            if let raison = Self.raisonDeNePasRemplacer(cible) {
                // Pas de remplacement possible d'ici : on ouvre le DMG, l'utilisateur glisse l'app.
                Historique.info("mise à jour : \(raison), ouverture du DMG")
                etat = .disponible(v)
                NSWorkspace.shared.open(dmg)
                Self.alerte(
                    titre: "Glisse la nouvelle version dans Applications",
                    texte: "\(raison). Le DMG de la \(v.numero) vient de s'ouvrir : quitte O.V.E.R. Insomnie, puis glisse l'app sur Applications et remplace l'ancienne.",
                    boutons: ["OK"]
                )
                return
            }
            etat = .installation(v)
            let nouvelle = try await Self.extraireEtVerifier(dmg: dmg, dans: dossier, attendue: v.numero)
            // Une session a pu démarrer pendant la vérification : on attend sa fin.
            guard !gestionnaire.estActive else {
                etat = .disponible(v)
                installerApresSession = true
                return
            }
            try remplacerEtRelancer(cible: cible, nouvelle: nouvelle, dossier: dossier)
        } catch {
            Historique.erreur("mise à jour : \(error.localizedDescription)")
            etat = .echec(error.localizedDescription)
            try? FileManager.default.removeItem(at: dossier)
            Self.alerte(titre: "Mise à jour impossible", texte: "\(error.localizedDescription)\n\nRien n'a été changé.", boutons: ["OK"])
        }
    }

    /// Nil quand l'app peut se remplacer elle-même ; sinon, la raison.
    private nonisolated static func raisonDeNePasRemplacer(_ cible: URL) -> String? {
        let chemin = cible.path
        if chemin.contains("/AppTranslocation/") {
            return "L'app tourne depuis un emplacement temporaire de macOS"
        }
        if chemin.hasPrefix("/Volumes/") {
            return "L'app tourne depuis le DMG"
        }
        guard FileManager.default.isWritableFile(atPath: cible.deletingLastPathComponent().path) else {
            return "Le dossier de l'app n'est pas modifiable avec ton compte"
        }
        return nil
    }

    /// Lance l'assistant qui attend la fermeture de l'app, échange les deux
    /// versions et rouvre la nouvelle ; puis quitte.
    private func remplacerEtRelancer(cible: URL, nouvelle: URL, dossier: URL) throws {
        let script = dossier.appendingPathComponent("installer.sh")
        try Self.scriptInstallation.write(to: script, atomically: true, encoding: .utf8)
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/bash")
        p.arguments = [
            script.path,
            String(ProcessInfo.processInfo.processIdentifier),
            cible.path,
            nouvelle.path,
            dossier.path,
            gestionnaire.chemins.fichierHistorique.path,
        ]
        p.standardInput = FileHandle.nullDevice
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try p.run()
        Historique.info("mise à jour : l'app se ferme pour installer la nouvelle version")
        NSApp.terminate(nil)
    }

    /// Exécuté par /bin/bash, chemins passés en arguments (jamais dans le texte).
    private nonisolated static let scriptInstallation = #"""
    #!/bin/bash
    # O.V.E.R. Insomnie : remplace l'app par la nouvelle version, une fois l'app fermée.
    pid="$1"; cible="$2"; nouvelle="$3"; dossier="$4"; historique="$5"
    noter() { printf '%s [%s] mise à jour : %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$1" "$2" >> "$historique"; }
    for _ in $(seq 1 150); do
      kill -0 "$pid" 2>/dev/null || break
      sleep 0.2
    done
    if kill -0 "$pid" 2>/dev/null; then
      noter erreur "l'app ne s'est pas fermée en 30 s, mise à jour annulée"
      exit 1
    fi
    ancienne="$dossier/ancienne.app"
    rm -rf "$ancienne"
    if ! mv "$cible" "$ancienne"; then
      noter erreur "ancienne version impossible à déplacer, rien n'a changé"
      /usr/bin/open "$cible"
      exit 1
    fi
    if ! mv "$nouvelle" "$cible"; then
      noter erreur "nouvelle version impossible à mettre en place, retour à l'ancienne"
      mv "$ancienne" "$cible"
      /usr/bin/open "$cible"
      exit 1
    fi
    noter info "nouvelle version installée, relance"
    /usr/bin/open "$cible"
    case "$dossier" in
      */MisesAJour) rm -rf "$dossier" ;;
    esac
    """#

    // MARK: Réseau et vérifications (hors du fil principal)

    private nonisolated struct ReponseGitHub: Decodable {
        nonisolated struct Fichier: Decodable {
            let nom: String
            let adresse: URL
            let taille: Int
            enum CodingKeys: String, CodingKey {
                case nom = "name", adresse = "browser_download_url", taille = "size"
            }
        }
        let etiquette: String
        let notes: String?
        let page: URL
        let brouillon: Bool
        let preVersion: Bool
        let fichiers: [Fichier]
        enum CodingKeys: String, CodingKey {
            case etiquette = "tag_name", notes = "body", page = "html_url"
            case brouillon = "draft", preVersion = "prerelease", fichiers = "assets"
        }
    }

    private nonisolated static func requete(_ url: URL) -> URLRequest {
        var r = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
        r.setValue("O.V.E.R.-Insomnie/\(NumeroVersion.actuelle)", forHTTPHeaderField: "User-Agent")
        return r
    }

    nonisolated static func derniereVersion() async throws -> VersionPubliee? {
        guard let url = URL(string: "https://api.github.com/repos/\(depot)/releases/latest") else { return nil }
        var r = requete(url)
        r.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (donnees, reponse) = try await URLSession.shared.data(for: r)
        guard let http = reponse as? HTTPURLResponse else { throw ErreurMiseAJour(quoi: "réponse inattendue de GitHub") }
        // Aucune release publiée.
        if http.statusCode == 404 { return nil }
        guard http.statusCode == 200 else { throw ErreurMiseAJour(quoi: "GitHub a répondu \(http.statusCode)") }
        let release = try JSONDecoder().decode(ReponseGitHub.self, from: donnees)
        guard !release.brouillon, !release.preVersion, let numero = NumeroVersion(release.etiquette) else { return nil }
        let nomAttendu = "OVER-Insomnie-\(numero).dmg"
        guard let dmg = release.fichiers.first(where: { $0.nom == nomAttendu })
                ?? release.fichiers.first(where: { $0.nom.hasPrefix("OVER-Insomnie-") && $0.nom.hasSuffix(".dmg") }),
              dmg.adresse.scheme == "https"
        else {
            throw ErreurMiseAJour(quoi: "la release \(numero) n'a pas de fichier \(nomAttendu)")
        }
        let empreinte = release.fichiers.first { $0.nom == dmg.nom + ".sha256" }?.adresse
        return VersionPubliee(
            numero: numero,
            notes: release.notes ?? "",
            page: release.page,
            dmg: dmg.adresse,
            nomDMG: dmg.nom,
            tailleDMG: dmg.taille,
            empreinte: empreinte
        )
    }

    /// Télécharge le DMG, contrôle sa taille et, s'il est publié, son empreinte SHA-256.
    private nonisolated static func telecharger(_ v: VersionPubliee, dans dossier: URL) async throws -> URL {
        let (temporaire, reponse) = try await URLSession.shared.download(for: requete(v.dmg))
        guard (reponse as? HTTPURLResponse)?.statusCode == 200 else {
            try? FileManager.default.removeItem(at: temporaire)
            throw ErreurMiseAJour(quoi: "téléchargement de \(v.nomDMG) refusé")
        }
        let dmg = dossier.appendingPathComponent(v.nomDMG)
        try FileManager.default.moveItem(at: temporaire, to: dmg)
        let donnees = try Data(contentsOf: dmg, options: .mappedIfSafe)
        guard v.tailleDMG <= 0 || donnees.count == v.tailleDMG else {
            throw ErreurMiseAJour(quoi: "\(v.nomDMG) est incomplet (\(donnees.count) octets sur \(v.tailleDMG))")
        }
        if let adresse = v.empreinte {
            let (texte, reponseEmpreinte) = try await URLSession.shared.data(for: requete(adresse))
            guard (reponseEmpreinte as? HTTPURLResponse)?.statusCode == 200,
                  let attendue = String(decoding: texte, as: UTF8.self).split(whereSeparator: \.isWhitespace).first?.lowercased(),
                  attendue.count == 64
            else {
                throw ErreurMiseAJour(quoi: "empreinte de \(v.nomDMG) illisible")
            }
            let calculee = SHA256.hash(data: donnees).map { String(format: "%02x", $0) }.joined()
            guard calculee == attendue else {
                throw ErreurMiseAJour(quoi: "l'empreinte de \(v.nomDMG) ne correspond pas : fichier abîmé ou modifié")
            }
        }
        return dmg
    }

    /// Monte le DMG en lecture seule, copie l'app, démonte, puis vérifie la copie :
    /// signature Developer ID de l'équipe O.V.E.R., notarisation, identifiant, version.
    private nonisolated static func extraireEtVerifier(dmg: URL, dans dossier: URL, attendue: NumeroVersion) async throws -> URL {
        let montages = dossier.appendingPathComponent("montage", isDirectory: true)
        try FileManager.default.createDirectory(at: montages, withIntermediateDirectories: true)
        let montage = try await Commande.executer("/usr/bin/hdiutil", [
            "attach", "-nobrowse", "-readonly", "-noautoopen", "-mountrandom", montages.path, "-plist", dmg.path,
        ], delai: 120)
        guard montage.reussi else { throw ErreurMiseAJour(quoi: "DMG impossible à ouvrir : \(montage.erreurs)") }
        guard let point = pointDeMontage(montage.sortie) else { throw ErreurMiseAJour(quoi: "DMG ouvert, mais introuvable") }
        let nomApp = Bundle.main.bundleURL.lastPathComponent
        let copie = dossier.appendingPathComponent("nouvelle", isDirectory: true).appendingPathComponent(nomApp)
        let source = URL(fileURLWithPath: point).appendingPathComponent(nomApp)
        let copiage = try await Commande.executer("/usr/bin/ditto", [source.path, copie.path], delai: 120)
        _ = try? await Commande.executer("/usr/bin/hdiutil", ["detach", point, "-force"], delai: 60)
        guard copiage.reussi else { throw ErreurMiseAJour(quoi: "\(nomApp) introuvable dans le DMG") }

        let exigence = "anchor apple generic and identifier \"\(Bundle.main.bundleIdentifier ?? "")\""
            + " and certificate 1[field.1.2.840.113635.100.6.2.6] exists"
            + " and certificate leaf[field.1.2.840.113635.100.6.1.13] exists"
            + " and certificate leaf[subject.OU] = \"\(equipe)\""
        let signature = try await Commande.executer("/usr/bin/codesign", [
            "--verify", "--deep", "--strict", "-R", "=" + exigence, copie.path,
        ], delai: 60)
        guard signature.reussi else {
            throw ErreurMiseAJour(quoi: "la nouvelle version n'est pas signée par O.V.E.R. (\(signature.erreurs.trimmingCharacters(in: .whitespacesAndNewlines)))")
        }
        let gatekeeper = try await Commande.executer("/usr/sbin/spctl", ["--assess", "--type", "execute", "-v", copie.path], delai: 60)
        guard gatekeeper.reussi else {
            throw ErreurMiseAJour(quoi: "la nouvelle version n'est pas notarisée par Apple")
        }
        guard let paquet = Bundle(url: copie),
              paquet.bundleIdentifier == Bundle.main.bundleIdentifier,
              let numero = NumeroVersion(paquet.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""),
              numero == attendue
        else {
            throw ErreurMiseAJour(quoi: "le DMG ne contient pas la version \(attendue)")
        }
        Historique.info("mise à jour : \(nomApp) \(numero) signée par l'équipe \(equipe) et notarisée")
        return copie
    }

    private nonisolated static func pointDeMontage(_ plist: String) -> String? {
        guard let donnees = plist.data(using: .utf8),
              let racine = try? PropertyListSerialization.propertyList(from: donnees, format: nil) as? [String: Any],
              let entites = racine["system-entities"] as? [[String: Any]]
        else { return nil }
        return entites.compactMap { $0["mount-point"] as? String }.first
    }

    // MARK: Petits outils

    /// Les notes de la release, sans la mise en forme Markdown, coupées à 600 caractères.
    private static func resume(_ notes: String) -> String {
        let lignes = notes
            .replacingOccurrences(of: "\r", with: "")
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { ligne -> String in
                var l = ligne.trimmingCharacters(in: .whitespaces)
                while l.hasPrefix("#") { l.removeFirst() }
                return l.replacingOccurrences(of: "**", with: "").trimmingCharacters(in: .whitespaces)
            }
            .filter { !$0.hasPrefix("<") && !$0.hasPrefix("```") && !$0.hasPrefix("![") }
        var texte = lignes.joined(separator: "\n")
        while texte.contains("\n\n\n") { texte = texte.replacingOccurrences(of: "\n\n\n", with: "\n\n") }
        texte = texte.trimmingCharacters(in: .whitespacesAndNewlines)
        return texte.count > 600 ? String(texte.prefix(600)) + "\u{2026}" : texte
    }

    @discardableResult
    private static func alerte(titre: String, texte: String, boutons: [String]) -> NSApplication.ModalResponse {
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert()
        a.messageText = titre
        a.informativeText = texte
        if let icone = NSImage(named: "IconeOVER") { a.icon = icone }
        for b in boutons { a.addButton(withTitle: b) }
        return a.runModal()
    }
}
