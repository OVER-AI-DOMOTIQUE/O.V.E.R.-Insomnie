import Foundation

/// Réglages de l'utilisateur, enregistrés dans reglages.json.
/// Les clés absentes reprennent leur valeur par défaut, pour qu'un fichier
/// écrit par une version plus ancienne se relise sans erreur.
nonisolated struct Reglages: Codable, Equatable, Sendable {
    // Session
    /// Durée lancée par Entrée quand rien n'est tapé.
    var dureeParDefaut: TimeInterval = 4 * 3600
    /// Plafond d'une session, prolongations comprises : 30 jours.
    var dureeMaximale: TimeInterval = 30 * 24 * 3600
    /// Durées proposées dans les réglages.
    var durees: [TimeInterval] = Reglages.dureesParDefaut

    // Capot fermé (lot 6)
    var assombrirCapotFerme = true
    var sourdineCapotFerme = false
    var economieCapotFerme = true

    // Gel des apps (lot 7)
    /// Apps toujours gelées capot fermé.
    var listeGel: [String] = ["com.tinyspeck.slackmacgap", "net.whatsapp.WhatsApp", "com.hnc.Discord"]
    /// Geler aussi toutes les autres apps du Dock qui ne sont pas protégées.
    var gelerAutresApps = true
    var regleDocker = true
    /// Apps jamais gelées et jamais ralenties par App Nap.
    var appsProtegees: [String] = Reglages.appsProtegeesParDefaut

    // Économie d'énergie : écran
    /// Pendant une session, la luminosité passe à zéro après ce délai sans geste.
    var veilleEcran = true
    var delaiVeilleEcran: TimeInterval = 30

    // Mises à jour
    /// Une fois par jour, demander à GitHub s'il existe une version plus récente.
    var misesAJourAuto = true

    // Batterie
    /// Sur batterie, sous ce seuil : fin de la session et mise en veille du Mac.
    var arretBatterie = true
    var seuilArretBatterie = 25

    // Batterie et chaleur (lot 8)
    var seuilEconomie = 40
    var seuilFin = 10
    var reglesThermiques = true

    // Réseau (lot 9)
    var partageConnexion = ""
    var delaiRelanceTmux: TimeInterval = 90
    var ciblesTmux: [String] = []

    // App
    var lancementOuverture = false

    /// Délais proposés pour la veille de l'écran.
    static let delaisVeilleEcran: [TimeInterval] = [15, 30, 60, 120, 300, 600]
    /// Seuils proposés pour l'arrêt sur batterie faible.
    static let seuilsBatterie: [Int] = [10, 15, 20, 25, 30, 40, 50]

    static let dureesParDefaut: [TimeInterval] = [
        30 * 60, 3600, 2 * 3600, 4 * 3600, 8 * 3600, 12 * 3600, 24 * 3600, 3 * 24 * 3600,
    ]

    static let appsProtegeesParDefaut: [String] = [
        "com.openai.chat",                 // ChatGPT
        "com.openai.codex",                // Codex
        "com.anthropic.claudefordesktop",  // Claude
        "com.apple.Terminal",              // Terminal
        "com.googlecode.iterm2",           // iTerm2
        "com.mitchellh.ghostty",           // Ghostty
        "dev.warp.Warp-Stable",            // Warp
        "com.google.Chrome",               // Google Chrome
        "org.chromium.Chromium",           // Chromium
        "company.thebrowser.Browser",      // Arc
        "com.microsoft.VSCode",            // Visual Studio Code
        "com.todesktop.230313mzl4w4u92",   // Cursor
        "dev.zed.Zed",                     // Zed
        "com.docker.docker",               // Docker Desktop
        "io.tailscale.ipn.macsys",         // Tailscale
        "ai.elementlabs.lmstudio",         // LM Studio
        "com.electron.ollama",             // Ollama
    ]

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Reglages()
        dureeParDefaut = try c.decodeIfPresent(TimeInterval.self, forKey: .dureeParDefaut) ?? d.dureeParDefaut
        dureeMaximale = try c.decodeIfPresent(TimeInterval.self, forKey: .dureeMaximale) ?? d.dureeMaximale
        durees = try c.decodeIfPresent([TimeInterval].self, forKey: .durees) ?? d.durees
        assombrirCapotFerme = try c.decodeIfPresent(Bool.self, forKey: .assombrirCapotFerme) ?? d.assombrirCapotFerme
        sourdineCapotFerme = try c.decodeIfPresent(Bool.self, forKey: .sourdineCapotFerme) ?? d.sourdineCapotFerme
        economieCapotFerme = try c.decodeIfPresent(Bool.self, forKey: .economieCapotFerme) ?? d.economieCapotFerme
        listeGel = try c.decodeIfPresent([String].self, forKey: .listeGel) ?? d.listeGel
        gelerAutresApps = try c.decodeIfPresent(Bool.self, forKey: .gelerAutresApps) ?? d.gelerAutresApps
        regleDocker = try c.decodeIfPresent(Bool.self, forKey: .regleDocker) ?? d.regleDocker
        appsProtegees = try c.decodeIfPresent([String].self, forKey: .appsProtegees) ?? d.appsProtegees
        veilleEcran = try c.decodeIfPresent(Bool.self, forKey: .veilleEcran) ?? d.veilleEcran
        delaiVeilleEcran = try c.decodeIfPresent(TimeInterval.self, forKey: .delaiVeilleEcran) ?? d.delaiVeilleEcran
        misesAJourAuto = try c.decodeIfPresent(Bool.self, forKey: .misesAJourAuto) ?? d.misesAJourAuto
        arretBatterie = try c.decodeIfPresent(Bool.self, forKey: .arretBatterie) ?? d.arretBatterie
        seuilArretBatterie = try c.decodeIfPresent(Int.self, forKey: .seuilArretBatterie) ?? d.seuilArretBatterie
        seuilEconomie = try c.decodeIfPresent(Int.self, forKey: .seuilEconomie) ?? d.seuilEconomie
        seuilFin = try c.decodeIfPresent(Int.self, forKey: .seuilFin) ?? d.seuilFin
        reglesThermiques = try c.decodeIfPresent(Bool.self, forKey: .reglesThermiques) ?? d.reglesThermiques
        partageConnexion = try c.decodeIfPresent(String.self, forKey: .partageConnexion) ?? d.partageConnexion
        delaiRelanceTmux = try c.decodeIfPresent(TimeInterval.self, forKey: .delaiRelanceTmux) ?? d.delaiRelanceTmux
        ciblesTmux = try c.decodeIfPresent([String].self, forKey: .ciblesTmux) ?? d.ciblesTmux
        lancementOuverture = try c.decodeIfPresent(Bool.self, forKey: .lancementOuverture) ?? d.lancementOuverture
    }
}
