import AppKit
import Foundation

/// Le menu du clic droit sur le logo : des lignes d'état en lecture seule,
/// la mise à jour, puis Réglages… et Quitter, qui ne se trouvent que là.
///
/// La liste est pure (testable sans barre des menus) ; seule `menu(...)` touche AppKit.
enum MenuClicDroit {
    nonisolated struct Element: Equatable {
        nonisolated enum Genre: Equatable {
            case info
            case alerte
            case separateur
            case miseAJour
            case reglages
            case quitter
        }

        let titre: String
        let genre: Genre
    }

    static let titreReglages = "Réglages\u{2026}"
    static let titreQuitter = "Quitter O.V.E.R. Insomnie"

    static let titreRechercher = "Rechercher les mises à jour\u{2026}"

    /// La ligne de mise à jour : une action (installer, rechercher) ou un état.
    nonisolated enum LigneMiseAJour: Equatable {
        case rechercher
        case installer(String)
        case enCours(String)
        case apresSession(String)
    }

    static func elements(enCours: Bool, veilleTenue: Bool, restant: String, fin: Date?, droits: Bool, erreur: String?, miseAJour: LigneMiseAJour = .rechercher) -> [Element] {
        var liste: [Element] = []
        switch (enCours, veilleTenue) {
        case (true, true):
            let heure = fin.map { " (jusqu'à \($0.formatted(date: .omitted, time: .shortened)))" } ?? ""
            liste.append(Element(titre: "Veille désactivée selon le journal : encore \(restant)\(heure)", genre: .info))
        case (true, false):
            liste.append(Element(titre: "La veille n'est pas tenue : cette session ne garde pas le Mac éveillé", genre: .alerte))
        case (false, true):
            liste.append(Element(titre: "Veille encore désactivée sans session", genre: .alerte))
        case (false, false):
            liste.append(Element(titre: "Veille normale. Clique sur le logo pour démarrer une session", genre: .info))
        }
        if !droits {
            liste.append(Element(titre: "Droits administrateur absents : ouvre les réglages pour les installer", genre: .alerte))
        }
        if let erreur, !erreur.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            liste.append(Element(titre: "\u{26A0} \(erreur)", genre: .alerte))
        }
        liste.append(Element(titre: "", genre: .separateur))
        switch miseAJour {
        case .rechercher:
            liste.append(Element(titre: titreRechercher, genre: .miseAJour))
        case .installer(let version):
            liste.append(Element(titre: "Installer la version \(version)\u{2026}", genre: .miseAJour))
        case .enCours(let version):
            liste.append(Element(titre: "Mise à jour \(version) en cours\u{2026}", genre: .info))
        case .apresSession(let version):
            liste.append(Element(titre: "La version \(version) s'installera à la fin de la session", genre: .info))
        }
        liste.append(Element(titre: titreReglages, genre: .reglages))
        liste.append(Element(titre: titreQuitter, genre: .quitter))
        return liste
    }

    /// Lignes d'état en petit texte désactivé ; les alertes en orange.
    static func menu(_ elements: [Element], cible: AnyObject?, miseAJour: Selector, reglages: Selector, quitter: Selector) -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        let police = NSFont.menuFont(ofSize: NSFont.smallSystemFontSize)
        for element in elements {
            switch element.genre {
            case .separateur:
                menu.addItem(.separator())
            case .info, .alerte:
                let ligne = NSMenuItem(title: element.titre, action: nil, keyEquivalent: "")
                ligne.isEnabled = false
                var attributs: [NSAttributedString.Key: Any] = [.font: police]
                if element.genre == .alerte { attributs[.foregroundColor] = NSColor.systemOrange }
                ligne.attributedTitle = NSAttributedString(string: element.titre, attributes: attributs)
                menu.addItem(ligne)
            case .miseAJour:
                menu.addItem(action(titre: element.titre, selecteur: miseAJour, touche: "", cible: cible))
            case .reglages:
                menu.addItem(action(titre: element.titre, selecteur: reglages, touche: ",", cible: cible))
            case .quitter:
                menu.addItem(action(titre: element.titre, selecteur: quitter, touche: "q", cible: cible))
            }
        }
        return menu
    }

    private static func action(titre: String, selecteur: Selector, touche: String, cible: AnyObject?) -> NSMenuItem {
        let element = NSMenuItem(title: titre, action: selecteur, keyEquivalent: touche)
        if !touche.isEmpty { element.keyEquivalentModifierMask = .command }
        element.target = cible
        element.isEnabled = true
        return element
    }
}
