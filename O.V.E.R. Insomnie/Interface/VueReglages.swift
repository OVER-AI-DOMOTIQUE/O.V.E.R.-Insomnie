import AppKit
import Foundation
import ServiceManagement
import SwiftUI

/// Réglages de cette version. Les autres réglages du capot, du gel des
/// apps, de la batterie et du réseau arrivent avec leurs lots.
struct VueReglages: View {
    let gestionnaire: GestionnaireSession

    @State private var droits: Bool?
    @State private var installationEnCours = false
    @State private var erreurOuverture: String?

    var body: some View {
        Form {
            Section("Session") {
                Picker("Durée par défaut (Entrée sans rien taper)", selection: dureeParDefaut) {
                    ForEach(gestionnaire.reglages.durees, id: \.self) { d in
                        Text(Self.libelle(d)).tag(d)
                    }
                }
                LabeledContent("Durée maximale") {
                    Text(Self.libelle(gestionnaire.reglages.dureeMaximale)).foregroundStyle(.secondary)
                }
            }

            Section {
                Toggle("Éteindre le clavier quand le capot est fermé", isOn: assombrirCapotFerme)
            } header: {
                Text("Capot fermé")
            } footer: {
                Text("Pendant une session, le rétroéclairage du clavier est coupé à la fermeture du capot et remis comme avant à l'ouverture.")
            }

            Section {
                HStack {
                    switch droits {
                    case .some(true):
                        Label("Installés", systemImage: "checkmark.seal.fill").foregroundStyle(.green)
                    case .some(false):
                        Label("Absents", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    case .none:
                        Text("Vérification\u{2026}").foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(droits == true ? "Réinstaller" : "Installer") {
                        installer()
                    }
                    .disabled(installationEnCours)
                }
            } header: {
                Text("Droits administrateur")
            } footer: {
                Text("Une règle dans /etc/sudoers.d/over-insomnie laisse l'app lancer exactement 4 commandes sans mot de passe : pmset -a disablesleep 1 et 0, pmset -b lowpowermode 1 et 0.")
            }

            Section("App") {
                Toggle("Lancer à l'ouverture de session", isOn: lancementOuverture)
                if let erreurOuverture {
                    Text(erreurOuverture).font(.caption).foregroundStyle(.red)
                }
                Button("Ouvrir le journal") {
                    NSWorkspace.shared.open(gestionnaire.chemins.journaux)
                }
                LabeledContent("Version") {
                    Text(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .frame(minHeight: 460)
        .task { droits = await GardeSommeil.droitsInstalles() }
    }

    private var dureeParDefaut: Binding<TimeInterval> {
        Binding(
            get: { gestionnaire.reglages.dureeParDefaut },
            set: { valeur in
                gestionnaire.reglages.dureeParDefaut = valeur
                gestionnaire.enregistrerReglages()
            }
        )
    }

    private var assombrirCapotFerme: Binding<Bool> {
        Binding(
            get: { gestionnaire.reglages.assombrirCapotFerme },
            set: { valeur in
                gestionnaire.reglages.assombrirCapotFerme = valeur
                gestionnaire.enregistrerReglages()
            }
        )
    }

    private var lancementOuverture: Binding<Bool> {
        Binding(
            get: { gestionnaire.reglages.lancementOuverture },
            set: { oui in
                do {
                    if oui {
                        try SMAppService.mainApp.register()
                    } else {
                        try SMAppService.mainApp.unregister()
                    }
                    erreurOuverture = nil
                    // On n'enregistre que ce que macOS a vraiment appliqué.
                    gestionnaire.reglages.lancementOuverture = oui
                    gestionnaire.enregistrerReglages()
                } catch {
                    erreurOuverture = "Ouverture de session : \(error.localizedDescription)"
                    Historique.erreur("lancement à l'ouverture de session : \(error.localizedDescription)")
                }
            }
        )
    }

    private func installer() {
        installationEnCours = true
        Task { @MainActor in
            _ = await InstallationDroits.verifierOuInstaller()
            droits = await GardeSommeil.droitsInstalles()
            installationEnCours = false
        }
    }

    /// « 30 min », « 2 h », « 3 j ».
    static func libelle(_ secondes: TimeInterval) -> String {
        CalculsSession.texteRestant(secondes)
    }
}
