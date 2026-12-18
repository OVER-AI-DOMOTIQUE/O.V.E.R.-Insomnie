import SwiftUI

/// Couleurs de la marque O.V.E.R. : celles du logo (bleu canard, or, rouge
/// de l'œil), reprises par la paupière animée, les pastilles et les anneaux.
nonisolated enum Palette {
    static let bleuCanard = Color(red: 0x15 / 255, green: 0x60 / 255, blue: 0x6E / 255)        // #15606e
    static let bleuCanardClair = Color(red: 0x2B / 255, green: 0x8C / 255, blue: 0x9C / 255)   // #2b8c9c
    static let bleuCanardSombre = Color(red: 0x0C / 255, green: 0x3A / 255, blue: 0x43 / 255)  // #0c3a43
    static let or = Color(red: 0xE8 / 255, green: 0xB8 / 255, blue: 0x4B / 255)               // #e8b84b
    static let rouge = Color(red: 0xF3 / 255, green: 0x2A / 255, blue: 0x56 / 255)            // #f32a56
    /// Fond des pastilles dans la barre des menus : un bleu canard très sombre.
    static let fondPastille = Color(red: 0x0E / 255, green: 0x26 / 255, blue: 0x2C / 255)
}
