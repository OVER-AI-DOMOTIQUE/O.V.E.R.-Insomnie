import Foundation

/// Ce qui fait qu'un pid est bien « le processus que l'app a gelé » : son
/// heure de démarrage à la microseconde et l'identifiant du démarrage du Mac.
/// Un pid réutilisé, ou le même pid après un redémarrage, ne correspond pas.
nonisolated struct IdentiteProcessus: Codable, Equatable, Hashable, Sendable {
    /// Secondes depuis 1970, la valeur que `ps -o lstart` affiche.
    let demarrage: Int64
    let demarrageMicro: Int32
    /// `kern.bootsessionuuid`, stable pendant un démarrage du Mac.
    let sessionDemarrage: String
}

/// Un SIGSTOP noté dans le journal. Sans identité, l'entrée n'est jamais
/// relancée automatiquement : rien ne prouve que le processus arrêté est le nôtre.
nonisolated struct ProcessusGele: Codable, Equatable, Hashable, Sendable {
    let pid: Int32
    let identite: IdentiteProcessus?

    init(pid: Int32, identite: IdentiteProcessus?) {
        self.pid = pid
        self.identite = identite
    }

    // Clés à plat pour que le script de secours les lise avec plutil.
    private enum CodingKeys: String, CodingKey {
        case pid, demarrage, demarrageMicro, sessionDemarrage
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        pid = try c.decode(Int32.self, forKey: .pid)
        if let secondes = try c.decodeIfPresent(Int64.self, forKey: .demarrage),
           let micro = try c.decodeIfPresent(Int32.self, forKey: .demarrageMicro),
           let session = try c.decodeIfPresent(String.self, forKey: .sessionDemarrage) {
            identite = IdentiteProcessus(demarrage: secondes, demarrageMicro: micro, sessionDemarrage: session)
        } else {
            identite = nil
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(pid, forKey: .pid)
        if let identite {
            try c.encode(identite.demarrage, forKey: .demarrage)
            try c.encode(identite.demarrageMicro, forKey: .demarrageMicro)
            try c.encode(identite.sessionDemarrage, forKey: .sessionDemarrage)
        }
    }
}

/// Le journal : tout ce que l'app a changé sur le Mac et qu'elle doit défaire.
/// Écrit sur le disque AVANT chaque changement, et défait à partir du disque,
/// jamais de la mémoire.
nonisolated struct EtatMachine: Codable, Equatable, Sendable {
    var veilleDesactiveeParNous = false
    var economieActiveeParNous = false
    var processusGeles: [ProcessusGele] = []
    var dockerGele = false
    /// nil quand la sourdine capot fermé est désactivée ou que le capot est ouvert.
    var volumeSauve: Float?
    var sourdineSauvee: Bool?
    /// Luminosité de l'écran intégré (0…1) avant la fermeture du capot.
    var luminositeEcranSauvee: Float?
    /// Rétroéclairage du clavier (0…1) avant la fermeture du capot.
    var luminositeClavierSauvee: Float?
    /// « Régler la luminosité du clavier en faible lumière » avant la fermeture du capot.
    var reglageAutoClavierSauve: Bool?

    static let propre = EtatMachine()

    /// Vrai tant qu'au moins une entrée reste à défaire.
    var estSale: Bool {
        veilleDesactiveeParNous || economieActiveeParNous || aDesActionsCapot
    }

    /// Vrai quand une fermeture du capot a laissé quelque chose à défaire.
    var aDesActionsCapot: Bool {
        !processusGeles.isEmpty || dockerGele
            || volumeSauve != nil || sourdineSauvee != nil
            || luminositeEcranSauvee != nil || luminositeClavierSauvee != nil
            || reglageAutoClavierSauve != nil
    }

    init() {}

    private enum CodingKeys: String, CodingKey {
        case veilleDesactiveeParNous, economieActiveeParNous, processusGeles, dockerGele
        case volumeSauve, sourdineSauvee, luminositeEcranSauvee, luminositeClavierSauvee, reglageAutoClavierSauve
    }

    /// Tolère les clés absentes : un journal écrit par une version plus
    /// ancienne, ou modifié par le script de secours, se relit quand même.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        veilleDesactiveeParNous = try c.decodeIfPresent(Bool.self, forKey: .veilleDesactiveeParNous) ?? false
        economieActiveeParNous = try c.decodeIfPresent(Bool.self, forKey: .economieActiveeParNous) ?? false
        processusGeles = try c.decodeIfPresent([ProcessusGele].self, forKey: .processusGeles) ?? []
        dockerGele = try c.decodeIfPresent(Bool.self, forKey: .dockerGele) ?? false
        volumeSauve = try c.decodeIfPresent(Float.self, forKey: .volumeSauve)
        sourdineSauvee = try c.decodeIfPresent(Bool.self, forKey: .sourdineSauvee)
        luminositeEcranSauvee = try c.decodeIfPresent(Float.self, forKey: .luminositeEcranSauvee)
        luminositeClavierSauvee = try c.decodeIfPresent(Float.self, forKey: .luminositeClavierSauvee)
        reglageAutoClavierSauve = try c.decodeIfPresent(Bool.self, forKey: .reglageAutoClavierSauve)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(veilleDesactiveeParNous, forKey: .veilleDesactiveeParNous)
        try c.encode(economieActiveeParNous, forKey: .economieActiveeParNous)
        try c.encode(processusGeles, forKey: .processusGeles)
        try c.encode(dockerGele, forKey: .dockerGele)
        try c.encodeIfPresent(volumeSauve, forKey: .volumeSauve)
        try c.encodeIfPresent(sourdineSauvee, forKey: .sourdineSauvee)
        try c.encodeIfPresent(luminositeEcranSauvee, forKey: .luminositeEcranSauvee)
        try c.encodeIfPresent(luminositeClavierSauvee, forKey: .luminositeClavierSauvee)
        try c.encodeIfPresent(reglageAutoClavierSauve, forKey: .reglageAutoClavierSauve)
    }
}
