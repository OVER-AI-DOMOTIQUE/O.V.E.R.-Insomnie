import AppKit
import Foundation
import SwiftUI

/// Tout ce qui est dessiné dans l'élément de la barre des menus : le logo,
/// les trois emplacements de pastilles pendant la saisie, ou le compte à
/// rebours pendant une session.
///
/// La mise en page ne change que sur ce que le contrôleur modifie hors
/// animation (emplacements, phase, erreur) et annonce sa largeur une fois
/// par changement. Tout ce qui bouge à l'intérieur (pastilles, halo, compte
/// à rebours, rond) n'est qu'échelle, décalage et opacité, ancré à gauche :
/// la barre semble sortir du logo.
struct VueBarreMenus: View {
    let modele: ModeleBarreMenus
    let gestionnaire: GestionnaireSession
    let toucherLogo: () -> Void
    let toucherPastille: (SaisieDuree.Champ) -> Void
    let toucherCompte: () -> Void
    let maintenirFin: () -> Void
    let changementLargeur: (CGFloat) -> Void
    /// Où se trouve chaque pastille dans l'élément : le contrôleur s'en sert
    /// pour savoir laquelle est sous la souris (survol et molette).
    let cadrePastille: (SaisieDuree.Champ, CGRect) -> Void
    /// Le bouton ✓ : le même effet qu'Entrée.
    let toucherValider: () -> Void

    /// Repère commun aux pastilles et à l'hôte AppKit : origine en haut à gauche de l'élément.
    nonisolated static let espace = "barre"

    @Environment(\.accessibilityReduceMotion) private var reduireEnvironnement

    /// Échelle d'une pastille cachée (point de départ de l'ouverture).
    private static let echellePastilleCachee: CGFloat = 0.55
    /// Écart entre le logo et les emplacements, et entre les emplacements.
    private static let ecart: CGFloat = 7
    private static let coteLogo: CGFloat = 20
    /// Largeur mesurée de chaque emplacement, pour la distance du repli.
    @State private var largeursPastilles: [SaisieDuree.Champ: CGFloat] = [:]

    private var reduire: Bool { reduireEnvironnement || Mouvements.reduire }
    private var enCours: Bool { gestionnaire.estActive }
    /// Les deux à la fois : la phase peut avoir un temps de retard sur le gestionnaire.
    private var commandesEnCours: Bool { modele.phase == .enCours && enCours }
    private var afficheCompte: Bool { modele.phase == .demarrage || commandesEnCours }
    /// L'œil s'ouvre dès qu'Entrée lance une session : le clignement est la
    /// première réponse à la touche. Un démarrage refusé le referme.
    private var oeilOuvert: Bool { enCours || modele.phase == .demarrage }

    private var texteCompte: String {
        Self.texteCompte(provisoire: modele.compteProvisoire, direct: gestionnaire.texteCompteARebours, phase: modele.phase)
    }

    /// Une projection, quand il y en a une, passe avant le texte direct : une
    /// prolongation affiche sa nouvelle fin dès Entrée.
    static func texteCompte(provisoire: String?, direct: String, phase: ModeleBarreMenus.Phase) -> String {
        if let provisoire { return provisoire }
        if !direct.isEmpty { return direct }
        return phase == .demarrage ? ModeleBarreMenus.texteDemarrage : ""
    }

    var body: some View {
        HStack(spacing: Self.ecart) {
            logo
            if modele.emplacementsPresents {
                pastilles
                boutonValider
                if let erreur = modele.erreurDemarrage {
                    vueErreur(erreur)
                        .opacity(modele.erreurVisible ? 1 : 0)
                        .animation(Mouvements.base(reduire: reduire), value: modele.erreurVisible)
                }
            } else if afficheCompte {
                compte
                if commandesEnCours {
                    BoutonMaintenir(reduire: reduire, action: maintenirFin)
                        .transition(Mouvements.transitionAnneau(reduire: reduire))
                }
            }
        }
        .padding(.leading, 6)
        // Jamais animé : une marge interpolée annoncerait une largeur par image.
        .animation(nil) { $0.padding(.trailing, modele.emplacementsPresents ? 8 : 6) }
        .frame(height: NSStatusBar.system.thickness)
        .fixedSize()
        .contentShape(Rectangle())
        .onGeometryChange(for: CGFloat.self) { geometrie in
            geometrie.size.width
        } action: { largeur in
            changementLargeur(largeur)
        }
        // L'hôte garde la plus grande largeur déjà occupée : le contenu se
        // cale à gauche plutôt qu'au centre.
        .frame(maxWidth: .infinity, alignment: .leading)
        .coordinateSpace(.named(Self.espace))
    }

    private var logo: some View {
        VueLogoOVER(ouvert: oeilOuvert, reduire: reduire)
            .frame(width: Self.coteLogo, height: Self.coteLogo)
            .contentShape(Rectangle())
            .phaseAnimator([CGFloat(1), reduire ? 1 : 0.86, 1], trigger: modele.rebondLogo) { contenu, echelle in
                contenu.scaleEffect(echelle)
            } animation: { _ in
                Mouvements.vif(reduire: reduire)
            }
            .onTapGesture(perform: toucherLogo)
            .accessibilityLabel("O.V.E.R. Insomnie")
            // Au-dessus des pastilles : elles sortent de dessous le logo et y rentrent.
            .zIndex(20)
    }

    /// Les trois emplacements sont toujours dans la mise en page quand ils
    /// sont présents ; `pastillesVisibles` ne fait que grandir, déplacer et
    /// effacer leur contenu. À l'ouverture, chaque pastille sort de dessous
    /// le logo, glisse jusqu'à sa place en grandissant et devient nette, une
    /// après l'autre ; au repli, elle y rentre, la plus lointaine d'abord.
    private var pastilles: some View {
        ForEach(Array(SaisieDuree.Champ.allCases.enumerated()), id: \.element) { indice, champ in
            let visible = indice < modele.pastillesVisibles
            let repli = !visible && modele.repliEnCours && !reduire
            let pleine = visible || reduire
            // Cachée (avant l'ouverture comme après le repli) : sous le logo.
            let cachee = !visible && !reduire
            let echelle: CGFloat = repli ? Mouvements.echelleRepli : (pleine ? 1 : Self.echellePastilleCachee)
            let trajet: CGFloat = cachee ? distanceRepli(indice: indice) : 0
            PastilleDuree(
                champ: champ,
                texte: modele.saisie.texte(pour: champ),
                active: modele.champActif == champ,
                valide: modele.saisie.estValide(champ),
                haloVisible: modele.focusVisible,
                rebondFocus: modele.rebondFocus,
                rebondRefus: modele.rebondRefus,
                reduire: reduire,
                toucher: { toucherPastille(champ) }
            )
            // Cadre de mise en page, avant échelle et décalage : la position d'arrivée.
            .onGeometryChange(for: CGRect.self) { geometrie in
                geometrie.frame(in: .named(Self.espace))
            } action: { cadre in
                largeursPastilles[champ] = cadre.width
                cadrePastille(champ, cadre)
            }
            .scaleEffect(echelle, anchor: .leading)
            .offset(x: -trajet)
            .blur(radius: cachee ? Mouvements.flouApparition : 0)
            .opacity(visible ? 1 : 0)
            .accessibilityHidden(!visible)
            .transition(.asymmetric(insertion: visible ? Mouvements.transitionPastille(reduire: reduire) : .identity, removal: .identity))
            .zIndex(Double(10 - indice))
        }
    }

    /// Le ✓ arrive quand la dernière pastille est posée et part dès le début du repli.
    private var boutonValider: some View {
        let toutes = modele.pastillesVisibles == SaisieDuree.Champ.allCases.count
        return BoutonValider(
            pret: modele.saisie.total != nil,
            visible: toutes && !modele.repliEnCours,
            rebond: modele.rebondValider,
            reduire: reduire,
            aide: "Valider (Entrée)",
            action: toucherValider
        )
    }

    /// Distance qui pose le bord gauche de la pastille sous le milieu du logo.
    private func distanceRepli(indice: Int) -> CGFloat {
        let avant = SaisieDuree.Champ.allCases.prefix(indice).reduce(CGFloat(0)) { $0 + (largeursPastilles[$1] ?? 0) }
        return avant + Self.ecart * CGFloat(indice + 1) + Self.coteLogo / 2
    }

    private var compte: some View {
        Text(texteCompte)
            .font(.system(size: 13, weight: .medium, design: .rounded))
            .monospacedDigit()
            .contentTransition(.numericText(countsDown: true))
            .animation(Mouvements.tic(reduire: reduire), value: texteCompte)
            .padding(.trailing, 1)
            .transition(Mouvements.transitionCompte(reduire: reduire))
            .contentShape(Rectangle())
            .onTapGesture(perform: toucherCompte)
            .accessibilityLabel(modele.phase == .demarrage ? "Démarrage de la session" : "Temps restant \(texteCompte)")
    }

    private func vueErreur(_ texte: String) -> some View {
        Label(texte, systemImage: "exclamationmark.triangle.fill")
            .font(.system(size: 11, weight: .medium, design: .rounded))
            .labelStyle(.titleAndIcon)
            .foregroundStyle(Palette.rouge)
            .lineLimit(1)
            .fixedSize()
            .transition(.opacity.animation(Mouvements.base(reduire: reduire)))
            .accessibilityLabel("Démarrage impossible")
    }
}
