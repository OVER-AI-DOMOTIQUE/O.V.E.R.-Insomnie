import Foundation

/// Les trois pastilles de la barre des menus, en données pures.
///
/// Chaque champ vaut nil tant qu'il affiche son texte d'invite. Les chiffres
/// arrivent un par un ; un champ n'a jamais plus de deux chiffres ni plus que
/// son maximum : ce qui est affiché est toujours une valeur utilisable.
nonisolated struct SaisieDuree: Equatable, Sendable {
    nonisolated enum Champ: Int, CaseIterable, Hashable, Sendable {
        case jours
        case heures
        case minutes

        var invite: String {
            switch self {
            case .jours: return "Jours"
            case .heures: return "Heures"
            case .minutes: return "Minutes"
            }
        }

        /// Bulle d'aide de la pastille.
        var aide: String {
            let geste = " · tape un nombre ou tourne la molette"
            switch self {
            case .jours: return "Jusqu'à \(SaisieDuree.maxJours) jours" + geste
            case .heures: return "De 0 à \(SaisieDuree.maxHeures) heures" + geste
            case .minutes: return "De 0 à \(SaisieDuree.maxMinutes) minutes" + geste
            }
        }

        /// L'unité affichée après le nombre : « 4 h », « 30 min », « 2 j ».
        var unite: String {
            switch self {
            case .jours: return "j"
            case .heures: return "h"
            case .minutes: return "min"
            }
        }

        /// Le texte le plus large que la pastille affichera : il fixe sa largeur.
        var texteLePlusLarge: String { SaisieDuree.avecUnite(maximum, self) }

        /// Un cran de molette : un jour, une heure, ou cinq minutes.
        var pasMolette: Int {
            switch self {
            case .jours, .heures: return 1
            case .minutes: return 5
            }
        }

        var maximum: Int {
            switch self {
            case .jours: return SaisieDuree.maxJours
            case .heures: return SaisieDuree.maxHeures
            case .minutes: return SaisieDuree.maxMinutes
            }
        }

        var suivant: Champ { Champ(rawValue: (rawValue + 1) % Champ.allCases.count) ?? .jours }
        var precedent: Champ { Champ(rawValue: (rawValue + Champ.allCases.count - 1) % Champ.allCases.count) ?? .minutes }
    }

    static let maxJours = 30
    static let maxHeures = 23
    static let maxMinutes = 59
    static let maxChiffres = 2

    var jours: Int?
    var heures: Int?
    var minutes: Int?

    init(jours: Int? = nil, heures: Int? = nil, minutes: Int? = nil) {
        self.jours = jours
        self.heures = heures
        self.minutes = minutes
    }

    subscript(champ: Champ) -> Int? {
        get {
            switch champ {
            case .jours: return jours
            case .heures: return heures
            case .minutes: return minutes
            }
        }
        set {
            switch champ {
            case .jours: jours = newValue
            case .heures: heures = newValue
            case .minutes: minutes = newValue
            }
        }
    }

    var estVide: Bool { jours == nil && heures == nil && minutes == nil }

    func estValide(_ champ: Champ) -> Bool {
        guard let v = self[champ] else { return true }
        return v >= 0 && v <= champ.maximum
    }

    /// Secondes représentées, ou nil si un champ est hors limites ou si tout vaut zéro.
    var total: TimeInterval? {
        guard Champ.allCases.allSatisfy({ estValide($0) }) else { return nil }
        // Calcul découpé en étapes typées : d'un seul bloc, le compilateur abandonne.
        let j: Int = jours ?? 0
        let h: Int = heures ?? 0
        let m: Int = minutes ?? 0
        let secondes: Int = j * 86_400 + h * 3600 + m * 60
        return secondes > 0 ? TimeInterval(secondes) : nil
    }

    /// Le nombre suivi de son unité, séparés par une espace fine insécable.
    static func avecUnite(_ valeur: Int, _ champ: Champ) -> String {
        "\(valeur)\u{202F}\(champ.unite)"
    }

    func texte(pour champ: Champ) -> String? {
        self[champ].map { SaisieDuree.avecUnite($0, champ) }
    }

    /// Un cran de molette dans `champ` : `sens` positif monte, négatif descend.
    /// Les minutes avancent par multiples de 5 (7 → 10 en montant, 7 → 5 en
    /// descendant). On s'arrête au maximum ; à zéro le champ revient à son
    /// invite. Faux, sans rien changer, quand la limite est déjà atteinte.
    @discardableResult
    mutating func faireDefiler(_ sens: Int, dans champ: Champ) -> Bool {
        guard sens != 0 else { return false }
        let pas = champ.pasMolette
        let actuel: Int = self[champ] ?? 0
        if sens > 0 {
            guard actuel < champ.maximum else { return false }
            let suivant: Int = (actuel / pas + 1) * pas
            self[champ] = min(suivant, champ.maximum)
        } else {
            guard self[champ] != nil else { return false }
            let precedent: Int = actuel % pas == 0 ? actuel - pas : (actuel / pas) * pas
            self[champ] = precedent > 0 ? precedent : nil
        }
        return true
    }

    /// Vrai quand un chiffre de plus tiendrait encore dans `champ`.
    func accepteUnChiffre(dans champ: Champ) -> Bool {
        guard let v = self[champ] else { return true }
        return String(v).count < SaisieDuree.maxChiffres && v * 10 <= champ.maximum
    }

    /// Ajoute un chiffre (0…9) à `champ`. Faux, sans rien changer, si le champ
    /// est plein ou si le résultat dépasserait son maximum.
    @discardableResult
    mutating func ajouter(chiffre: Int, a champ: Champ) -> Bool {
        guard (0...9).contains(chiffre) else { return false }
        let actuel = self[champ]
        if actuel == 0 && chiffre == 0 { return false }
        if let a = actuel, String(a).count >= SaisieDuree.maxChiffres { return false }
        let propose = (actuel ?? 0) * 10 + chiffre
        guard propose <= champ.maximum else { return false }
        self[champ] = propose
        return true
    }

    /// Efface le dernier chiffre. Faux quand le champ était déjà vide, pour
    /// que l'appelant passe à la pastille précédente.
    @discardableResult
    mutating func effacer(_ champ: Champ) -> Bool {
        guard let v = self[champ] else { return false }
        self[champ] = v < 10 ? nil : v / 10
        return true
    }
}
