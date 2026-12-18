import AppKit
import Foundation

/// Installe, une seule fois, la règle sudoers qui laisse l'app lancer ses
/// 4 commandes pmset sans mot de passe. Le mot de passe est demandé par la
/// fenêtre standard de macOS, jamais par l'app.
///
/// Contenu de /etc/sudoers.d/over-insomnie :
///   <utilisateur> ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 1
///   <utilisateur> ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 0
///   <utilisateur> ALL=(root) NOPASSWD: /usr/bin/pmset -b lowpowermode 1
///   <utilisateur> ALL=(root) NOPASSWD: /usr/bin/pmset -b lowpowermode 0
enum InstallationDroits {
    static let commandesAutorisees = [
        "-a disablesleep 1", "-a disablesleep 0", "-b lowpowermode 1", "-b lowpowermode 0",
    ]

    /// Vrai quand les droits sont là, ou viennent d'être installés.
    static func verifierOuInstaller() async -> Bool {
        if await GardeSommeil.droitsInstalles() { return true }
        guard demanderAccord() else {
            Historique.info("installation des droits refusée")
            return false
        }
        return await installer()
    }

    /// Explique pourquoi le mot de passe va être demandé.
    private static func demanderAccord() -> Bool {
        NSApp.activate(ignoringOtherApps: true)
        let alerte = NSAlert()
        // Posé à la main : macOS peut garder en cache une ancienne icône de l'app.
        if let icone = NSImage(named: "IconeOVER") { alerte.icon = icone }
        alerte.messageText = "Autoriser O.V.E.R. Insomnie à désactiver la veille"
        alerte.informativeText = """
        Pour garder ton Mac éveillé capot fermé, l'app doit lancer la commande système pmset en administrateur.

        macOS va te demander ton mot de passe une seule fois. L'app pourra ensuite lancer exactement 4 commandes, sans rien d'autre :
        • pmset -a disablesleep 1 et 0 (désactiver et rétablir la veille)
        • pmset -b lowpowermode 1 et 0 (Économie d'énergie)

        Attention : n'importe quel programme lancé sous ton compte pourra aussi utiliser ces 4 commandes.
        """
        alerte.addButton(withTitle: "Continuer")
        alerte.addButton(withTitle: "Plus tard")
        return alerte.runModal() == .alertFirstButtonReturn
    }

    private static func installer() async -> Bool {
        let utilisateur = NSUserName()
        // Le nom entre dans une commande lancée en administrateur : on n'accepte
        // que des caractères sans danger.
        guard utilisateur.range(of: "^[A-Za-z0-9._-]+$", options: .regularExpression) != nil else {
            Historique.erreur("nom d'utilisateur inattendu, installation des droits annulée")
            return false
        }
        let lignes = commandesAutorisees
            .map { "'\(utilisateur) ALL=(root) NOPASSWD: /usr/bin/pmset \($0)'" }
            .joined(separator: " ")
        // Le fichier est écrit, vérifié par visudo puis installé par root lui-même :
        // aucun fichier modifiable par l'utilisateur n'est copié en administrateur.
        let shell = "/bin/mkdir -p /etc/sudoers.d && t=$(/usr/bin/mktemp /tmp/over-insomnie.XXXXXX) && /usr/bin/printf '%s\\n' \(lignes) > \"$t\" && /usr/sbin/visudo -cf \"$t\" && /usr/bin/install -m 0440 -o root -g wheel \"$t\" \(Chemins.fichierSudoers); r=$?; /bin/rm -f \"$t\"; exit $r"
        let invite = "O.V.E.R. Insomnie a besoin de ton mot de passe une seule fois pour pouvoir désactiver la veille."
        let script = "do shell script \"\(echapper(shell))\" with prompt \"\(echapper(invite))\" with administrator privileges"
        do {
            let r = try await Commande.executer("/usr/bin/osascript", ["-e", script], delai: 300)
            if !r.reussi {
                Historique.erreur("installation des droits : \(r.erreurs.trimmingCharacters(in: .whitespacesAndNewlines))")
            }
        } catch {
            Historique.erreur("installation des droits : \(error.localizedDescription)")
        }
        let ok = await GardeSommeil.droitsInstalles()
        Historique.info(ok ? "droits administrateur installés" : "droits administrateur toujours absents")
        return ok
    }

    /// Échappe une chaîne pour un littéral AppleScript entre guillemets.
    private static func echapper(_ texte: String) -> String {
        texte.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
    }
}
