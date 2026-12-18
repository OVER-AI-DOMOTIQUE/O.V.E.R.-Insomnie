import AppKit
import Foundation
import SwiftUI

/// La fenêtre des réglages, tenue par AppKit plutôt que par la scène
/// `Settings` de SwiftUI : une app de barre des menus n'a ni menu d'app ni
/// fenêtre active, et la scène ne s'ouvre pas de façon fiable.
final class FenetreReglages {
    private var fenetre: NSWindow?
    private let contenu: () -> AnyView

    init(contenu: @escaping () -> AnyView) {
        self.contenu = contenu
    }

    /// Une app de barre des menus doit s'activer, sinon la fenêtre s'ouvre derrière.
    func afficher() {
        let f = fenetre ?? fabriquer()
        fenetre = f
        NSApp.activate(ignoringOtherApps: true)
        if !f.isVisible { f.center() }
        f.makeKeyAndOrderFront(nil)
    }

    private func fabriquer() -> NSWindow {
        let hote = NSHostingController(rootView: contenu())
        let f = NSWindow(contentViewController: hote)
        f.title = "Réglages d'O.V.E.R. Insomnie"
        f.styleMask = [.titled, .closable, .miniaturizable]
        // Fermer ne détruit pas la fenêtre : on rouvre la même.
        f.isReleasedWhenClosed = false
        f.setContentSize(hote.view.fittingSize)
        f.isRestorable = false
        return f
    }
}
