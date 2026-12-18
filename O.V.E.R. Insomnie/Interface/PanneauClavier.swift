import AppKit
import Foundation

/// La fenêtre invisible qui reçoit le clavier pendant que les pastilles sont ouvertes.
///
/// Les pastilles lisent le clavier par un moniteur d'évènements local, qui
/// ne voit que ce qu'AppKit envoie à la fenêtre active de l'app. L'app vit
/// tout entière dans la barre des menus et n'a pas de fenêtre : sans ce
/// panneau, les chiffres partiraient dans l'app de devant.
///
/// C'est un NSPanel qui ne s'active pas : il reçoit le clavier sans faire
/// passer l'app au premier plan, comme Spotlight. Le fermer rend le clavier.
final class PanneauClavier: NSPanel {
    /// Une fenêtre sans bordure refuse le clavier par défaut.
    override var canBecomeKey: Bool { true }

    convenience init() {
        self.init(
            contentRect: NSRect(x: 0, y: 0, width: 1, height: 1),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        // Jamais un clic : l'élément de la barre et le moniteur global gèrent la souris.
        ignoresMouseEvents = true
        level = .statusBar
        isExcludedFromWindowsMenu = true
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
    }

    /// Posé sur l'élément de la barre, pour s'ouvrir sur le bon écran et le bon bureau.
    func placer(sur bouton: NSStatusBarButton) {
        guard let ancre = bouton.window?.convertToScreen(bouton.bounds) else { return }
        setFrameOrigin(NSPoint(x: ancre.midX, y: ancre.minY))
    }
}
