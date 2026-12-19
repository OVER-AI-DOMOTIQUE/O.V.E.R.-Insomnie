import AppKit
import Foundation
import ServiceManagement
import SwiftUI

/// Réglages de cette version. Les autres réglages du capot, du gel des
/// apps, de la chaleur et du réseau arrivent avec leurs lots.
struct VueReglages: View {
    let gestionnaire: GestionnaireSession
    let misesAJour: MisesAJour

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
                Toggle("Éteindre l'écran quand je ne m'en sers pas", isOn: veilleEcran)
                Picker("Après", selection: delaiVeilleEcran) {
                    ForEach(Reglages.delaisVeilleEcran, id: \.self) { d in
                        Text(Self.libelleDelai(d)).tag(d)
                    }
                }
                .disabled(!gestionnaire.reglages.veilleEcran)
            } header: {
                Text("Écran")
            } footer: {
                Text("Pendant une session, la luminosité de l'écran passe à zéro après ce délai sans toucher la souris ni le clavier, puis revient dès le moindre geste. Le Mac reste éveillé, il économise juste l'écran. Pas pendant une vidéo ou une présentation.")
            }

            Section {
                Toggle("Arrêter la session et mettre le Mac en veille", isOn: arretBatterie)
                Picker("Quand la batterie atteint", selection: seuilArretBatterie) {
                    ForEach(Reglages.seuilsBatterie, id: \.self) { p in
                        Text("\(p) %").tag(p)
                    }
                }
                .disabled(!gestionnaire.reglages.arretBatterie)
            } header: {
                Text("Batterie")
            } footer: {
                Text("Sur batterie seulement : une notification prévient 5 % avant, et aucune session ne démarre sous ce seuil sans le chargeur.")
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

            Section {
                Toggle("Rechercher les mises à jour chaque jour", isOn: misesAJourAuto)
                HStack(spacing: 8) {
                    etatMiseAJour
                    Spacer()
                    boutonMiseAJour
                }
            } header: {
                Text("Mises à jour")
            } footer: {
                Text("Une fois par jour, l'app demande à GitHub le numéro de la dernière version, et rien d'autre. Avant d'installer, elle vérifie que la nouvelle version est signée par O.V.E.R. et notarisée par Apple. Jamais pendant une session.")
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
        .frame(minHeight: 700)
        .task { droits = await GardeSommeil.droitsInstalles() }
    }

    @ViewBuilder private var etatMiseAJour: some View {
        switch misesAJour.etat {
        case .inconnu:
            Text("Pas encore vérifié").foregroundStyle(.secondary)
        case .verification:
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text("Vérification\u{2026}").foregroundStyle(.secondary)
            }
        case .aJour(let date):
            Label("À jour, vérifié \(date.formatted(.relative(presentation: .named)))", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
        case .disponible(let v):
            HStack(spacing: 6) {
                Label("Version \(v.numero.description) disponible", systemImage: "arrow.down.circle.fill").foregroundStyle(.blue)
                Link("Nouveautés", destination: v.page).font(.caption)
            }
        case .telechargement(let v):
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text("Téléchargement de la \(v.numero.description)\u{2026}").foregroundStyle(.secondary)
            }
        case .installation(let v):
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text("Vérification de la \(v.numero.description)\u{2026}").foregroundStyle(.secondary)
            }
        case .echec(let message):
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .lineLimit(2)
        }
    }

    @ViewBuilder private var boutonMiseAJour: some View {
        let libelle: String = {
            if let v = misesAJour.versionDisponible {
                return misesAJour.installerApresSession && gestionnaire.estActive ? "Prévue en fin de session" : "Installer la \(v.numero.description)\u{2026}"
            }
            return "Rechercher"
        }()
        Button(libelle) {
            Task { @MainActor in await misesAJour.actionUtilisateur() }
        }
        .disabled(misesAJour.occupe || (misesAJour.installerApresSession && gestionnaire.estActive))
    }

    private var misesAJourAuto: Binding<Bool> {
        Binding(
            get: { gestionnaire.reglages.misesAJourAuto },
            set: { valeur in
                gestionnaire.reglages.misesAJourAuto = valeur
                gestionnaire.enregistrerReglages()
                if valeur { Task { @MainActor in await misesAJour.verifierSiDu() } }
            }
        )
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

    private var veilleEcran: Binding<Bool> {
        Binding(
            get: { gestionnaire.reglages.veilleEcran },
            set: { valeur in
                gestionnaire.reglages.veilleEcran = valeur
                gestionnaire.enregistrerReglages()
                gestionnaire.appliquerReglagesEcran()
            }
        )
    }

    private var delaiVeilleEcran: Binding<TimeInterval> {
        Binding(
            get: { gestionnaire.reglages.delaiVeilleEcran },
            set: { valeur in
                gestionnaire.reglages.delaiVeilleEcran = valeur
                gestionnaire.enregistrerReglages()
                gestionnaire.appliquerReglagesEcran()
            }
        )
    }

    private var arretBatterie: Binding<Bool> {
        Binding(
            get: { gestionnaire.reglages.arretBatterie },
            set: { valeur in
                gestionnaire.reglages.arretBatterie = valeur
                gestionnaire.enregistrerReglages()
            }
        )
    }

    private var seuilArretBatterie: Binding<Int> {
        Binding(
            get: { gestionnaire.reglages.seuilArretBatterie },
            set: { valeur in
                gestionnaire.reglages.seuilArretBatterie = valeur
                gestionnaire.enregistrerReglages()
            }
        )
    }

    /// « 15 s », « 1 min », « 10 min ».
    static func libelleDelai(_ d: TimeInterval) -> String {
        d < 60 ? "\(Int(d)) s" : "\(Int(d / 60)) min"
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
