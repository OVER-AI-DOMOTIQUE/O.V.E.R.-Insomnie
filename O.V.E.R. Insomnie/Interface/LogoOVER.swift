import CoreGraphics
import SwiftUI

/// Où se trouve l'œil dans l'image « LogoBarre » : le vrai logo O.V.E.R.
/// recadré sur son hexagone (carré de 840 unités autour de l'œil, comme
/// `O.V.E.R. Insomnie - Logo.svg` vu de près). Toutes les mesures sont des
/// fractions du côté de l'image, l'œil est au centre.
nonisolated enum GeometrieOeil {
    /// Le nom de l'image dans Assets.xcassets.
    static let nomImage = "LogoBarre"
    /// Rayon de la paupière : juste la lentille, à l'intérieur de l'anneau doré
    /// (lentille 180, anneau de 179 à 193, sur 840).
    static let rayon: CGFloat = 0.2155
    /// Épaisseur du liseré doré au bord de la paupière, au milieu du clignement.
    static let epaisseurBord: CGFloat = 0.16

    static func centre(dans rect: CGRect) -> CGPoint { CGPoint(x: rect.midX, y: rect.midY) }
    static func rayon(dans rect: CGRect) -> CGFloat { rayon * min(rect.width, rect.height) }

    /// La lentille : sert de découpe à la paupière.
    static func lentille(dans rect: CGRect) -> Path {
        let c = centre(dans: rect)
        let r = rayon(dans: rect)
        return Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
    }

    /// Hauteur du point de contrôle du bord de la paupière. Le bord va de la
    /// demi-lentille basse (progression 0, œil fermé, tout est couvert) à la
    /// demi-lentille haute (progression 1, œil ouvert, rien n'est couvert).
    private static func hauteurBord(centre c: CGPoint, k: CGFloat, progression: CGFloat) -> CGFloat {
        c.y + k * (1 - 2 * min(max(progression, 0), 1))
    }

    /// La paupière : la zone entre le haut de la lentille et son bord.
    static func paupiere(dans rect: CGRect, progression: CGFloat) -> Path {
        let c = centre(dans: rect)
        let r = rayon(dans: rect)
        // Un demi-cercle en une seule courbe de Bézier : points de contrôle à 4/3 r.
        let k = 4 / 3 * r
        let gauche = CGPoint(x: c.x - r, y: c.y)
        let droite = CGPoint(x: c.x + r, y: c.y)
        let h = hauteurBord(centre: c, k: k, progression: progression)
        var chemin = Path()
        chemin.move(to: gauche)
        chemin.addCurve(to: droite, control1: CGPoint(x: gauche.x, y: c.y - k), control2: CGPoint(x: droite.x, y: c.y - k))
        chemin.addCurve(to: gauche, control1: CGPoint(x: droite.x, y: h), control2: CGPoint(x: gauche.x, y: h))
        chemin.closeSubpath()
        return chemin
    }

    /// Le liseré doré du bord, déjà épaissi en surface : il naît et meurt avec
    /// le clignement (épaisseur nulle œil fermé comme œil ouvert).
    static func bord(dans rect: CGRect, progression: CGFloat) -> Path {
        let p = min(max(progression, 0), 1)
        let c = centre(dans: rect)
        let r = rayon(dans: rect)
        let k = 4 / 3 * r
        let epaisseur = r * epaisseurBord * sin(.pi * p)
        guard epaisseur > 0.01 else { return Path() }
        let h = hauteurBord(centre: c, k: k, progression: p)
        var ligne = Path()
        ligne.move(to: CGPoint(x: c.x + r, y: c.y))
        ligne.addCurve(to: CGPoint(x: c.x - r, y: c.y), control1: CGPoint(x: c.x + r, y: h), control2: CGPoint(x: c.x - r, y: h))
        return ligne.strokedPath(StrokeStyle(lineWidth: epaisseur, lineCap: .round))
    }
}

/// La lentille de l'œil.
nonisolated struct FormeLentille: Shape {
    func path(in rect: CGRect) -> Path { GeometrieOeil.lentille(dans: rect) }
}

/// La paupière, animable : 0 fermée, 1 ouverte.
nonisolated struct FormePaupiere: Shape {
    var progression: CGFloat

    var animatableData: CGFloat {
        get { progression }
        set { progression = newValue }
    }

    func path(in rect: CGRect) -> Path { GeometrieOeil.paupiere(dans: rect, progression: progression) }
}

/// Le liseré doré au bord de la paupière, animable comme elle.
nonisolated struct FormeBordPaupiere: Shape {
    var progression: CGFloat

    var animatableData: CGFloat {
        get { progression }
        set { progression = newValue }
    }

    func path(in rect: CGRect) -> Path { GeometrieOeil.bord(dans: rect, progression: progression) }
}

/// Le logo O.V.E.R. dans la barre des menus, en couleur : hexagone bleu
/// canard, circuits dorés, œil rouge.
///
/// Au repos l'œil est fermé : une paupière bleu canard couvre la lentille
/// rouge. Quand une session tient le Mac éveillé, la paupière se lève en
/// deux temps (entrouverte, un temps, grand ouverte), un liseré doré à son
/// bord, et l'œil rouge apparaît ; à la fin, elle s'alourdit puis se ferme.
/// Avec « Réduire les animations », la paupière s'efface en fondu.
struct VueLogoOVER: View {
    /// 0 fermé, 1 ouvert : l'état voulu.
    let progression: CGFloat
    let reduire: Bool
    var cote: CGFloat = 20

    /// L'état affiché, qui suit `progression` étape par étape.
    @State private var affichee: CGFloat?
    @State private var sequence: Task<Void, Never>?

    init(ouvert: Bool, reduire: Bool, cote: CGFloat = 20) {
        self.progression = ouvert ? 1 : 0
        self.reduire = reduire
        self.cote = cote
    }

    private var paupiere: CGFloat { affichee ?? progression }

    /// Le dégradé de la paupière, calé sur la lentille (pas sur tout le logo).
    private var degradePaupiere: LinearGradient {
        LinearGradient(
            stops: [
                .init(color: Palette.bleuCanardClair, location: 0),
                .init(color: Palette.bleuCanard, location: 0.55),
                .init(color: Palette.bleuCanardSombre, location: 1),
            ],
            startPoint: UnitPoint(x: 0.5, y: 0.5 - GeometrieOeil.rayon),
            endPoint: UnitPoint(x: 0.5, y: 0.5 + GeometrieOeil.rayon)
        )
    }

    var body: some View {
        ZStack {
            Image(GeometrieOeil.nomImage)
                .resizable()
                .interpolation(.high)
                .antialiased(true)
            ZStack {
                FormePaupiere(progression: reduire ? 0 : paupiere)
                    .fill(degradePaupiere)
                    .opacity(reduire ? 1 - paupiere : 1)
                FormeBordPaupiere(progression: reduire ? 0 : paupiere)
                    .fill(Palette.or)
            }
            .clipShape(FormeLentille())
        }
        .frame(width: cote, height: cote)
        .accessibilityHidden(true)
        .onAppear { affichee = progression }
        .onChange(of: progression) { _, cible in jouer(vers: cible) }
        .onDisappear { sequence?.cancel() }
    }

    /// Joue les étapes vers `cible`. Un changement en cours de route repart
    /// de la position où est la paupière à cet instant.
    private func jouer(vers cible: CGFloat) {
        sequence?.cancel()
        if reduire {
            withAnimation(Mouvements.clignementReduit) { affichee = cible }
            return
        }
        let etapes = cible > 0.5 ? Mouvements.etapesOuverture : Mouvements.etapesFermeture
        sequence = Task { @MainActor in
            for etape in etapes {
                guard !Task.isCancelled else { return }
                withAnimation(etape.animation) { affichee = etape.valeur }
                try? await Task.sleep(for: .seconds(etape.attente))
            }
        }
    }
}
