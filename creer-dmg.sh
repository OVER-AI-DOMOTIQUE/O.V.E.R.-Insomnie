#!/bin/bash
# Fabrique le DMG d'O.V.E.R. Insomnie, signé Developer ID et notarisé par
# Apple, prêt à mettre en ligne sur iaover.fr ou GitHub.
#
#   ./creer-dmg.sh
#
# Deux préparatifs, une seule fois (voir LISEZMOI.md, section « Publier ») :
#   1. un certificat « Developer ID Application » dans le trousseau ;
#   2. un profil de notarisation enregistré par notarytool.
#
# Étapes : compilation Release (Intel + puce Apple), export Developer ID,
# notarisation et agrafage de l'app, DMG mis en page, signature, notarisation
# et agrafage du DMG, contrôle Gatekeeper, empreinte SHA-256.
# Rien n'est envoyé ailleurs que chez Apple ; le résultat est dans dist/.
set -euo pipefail

RACINE="$(cd "$(dirname "$0")" && pwd)"
NOM_APP="O.V.E.R. Insomnie"
PROJET="$RACINE/$NOM_APP.xcodeproj"
SCHEMA="$NOM_APP"
EQUIPE="75BTAGQ27G"
PROFIL_NOTARISATION="${PROFIL_NOTARISATION:-OVER-notarisation}"
DISTRIBUTION="$RACINE/Distribution"
TRAVAIL="$RACINE/build"
SORTIE="$RACINE/dist"
# Centres des icônes dans la fenêtre du DMG : les mêmes que dans construire_fond_dmg.py.
POSITION_APP="170, 200"
POSITION_APPLICATIONS="490, 200"

etape() { printf '\n\033[1;33m▸ %s\033[0m\n' "$*"; }
info() { printf '  %s\n' "$*"; }
avertir() { printf '\033[0;33m  ! %s\033[0m\n' "$*"; }
erreur() { printf '\n\033[1;31m✗ %s\033[0m\n' "$*" >&2; exit 1; }

PERIPHERIQUE=""
nettoyer() {
  # Un DMG de travail resté monté après une erreur est démonté.
  if [[ -n "$PERIPHERIQUE" ]]; then
    hdiutil detach "$PERIPHERIQUE" -quiet -force >/dev/null 2>&1 || true
  fi
}
trap nettoyer EXIT

# ─── 0. Vérifications ────────────────────────────────────────────────────────
etape "Vérifications"
[[ "$(uname)" == "Darwin" ]] || erreur "Ce script se lance sur le Mac."
# xcodebuild a besoin d'Xcode lui-même : quand xcode-select pointe sur les
# seuls outils en ligne de commande, on prend Xcode pour ce script, sans
# rien changer au réglage du Mac.
if [[ "$(xcode-select -p 2>/dev/null || true)" != *.app/Contents/Developer ]]; then
  XCODE="$(mdfind "kMDItemCFBundleIdentifier == 'com.apple.dt.Xcode'" 2>/dev/null | head -n 1 || true)"
  [[ -n "$XCODE" ]] || XCODE="/Applications/Xcode.app"
  [[ -d "$XCODE/Contents/Developer" ]] || erreur "Xcode introuvable (cherché : $XCODE)."
  export DEVELOPER_DIR="$XCODE/Contents/Developer"
fi
command -v xcodebuild >/dev/null || erreur "Xcode introuvable."
info "Xcode : $(xcodebuild -version 2>/dev/null | head -n 1 || true) ($(xcode-select -p 2>/dev/null || true)${DEVELOPER_DIR:+ → $DEVELOPER_DIR})"
[[ -d "$PROJET" ]] || erreur "Projet introuvable : $PROJET"
for f in ExportOptions.plist fond-dmg.png fond-dmg@2x.png; do
  [[ -f "$DISTRIBUTION/$f" ]] || erreur "Fichier manquant : Distribution/$f"
done

# L'identité Developer ID de l'équipe, par son empreinte (aucune ambiguïté).
IDENTITE="$(awk -v equipe="($EQUIPE)" \
  '/Developer ID Application: / && index($0, equipe) { print $2; exit }' \
  < <(security find-identity -v -p codesigning) || true)"
if [[ -z "$IDENTITE" ]]; then
  erreur "Pas de certificat « Developer ID Application » pour l'équipe $EQUIPE dans le trousseau.
  Crée-le sur developer.apple.com › Certificates › + › Developer ID Application (étapes dans LISEZMOI.md, « Publier »)."
fi
info "Certificat Developer ID : $(security find-identity -v -p codesigning | grep "$IDENTITE" | sed -E 's/.*"(.*)"/\1/')"

if ! xcrun notarytool history --keychain-profile "$PROFIL_NOTARISATION" >/dev/null 2>&1; then
  erreur "Profil de notarisation « $PROFIL_NOTARISATION » absent ou refusé. Lance une fois :
  xcrun notarytool store-credentials \"$PROFIL_NOTARISATION\" --apple-id TON_APPLE_ID --team-id $EQUIPE
  (le mot de passe demandé est un mot de passe pour app, créé sur account.apple.com)."
fi
info "Profil de notarisation : $PROFIL_NOTARISATION"

# Un ancien DMG du même nom encore monté brouillerait la mise en page du Finder.
[[ ! -d "/Volumes/$NOM_APP" ]] || erreur "Éjecte d'abord le disque « $NOM_APP » (Finder › Éjecter), puis relance."

rm -rf "$TRAVAIL"
mkdir -p "$TRAVAIL" "$SORTIE"

# ─── 1. Compilation et export ────────────────────────────────────────────────
etape "Compilation Release (Intel + puce Apple)"
ARCHIVE="$TRAVAIL/$NOM_APP.xcarchive"
if ! xcodebuild -project "$PROJET" -scheme "$SCHEMA" -configuration Release \
     -destination "generic/platform=macOS" -archivePath "$ARCHIVE" \
     -allowProvisioningUpdates archive >"$TRAVAIL/compilation.log" 2>&1; then
  tail -n 30 "$TRAVAIL/compilation.log"
  erreur "La compilation a échoué (journal complet : build/compilation.log)."
fi
info "Archive prête."

etape "Export signé Developer ID"
if ! xcodebuild -exportArchive -archivePath "$ARCHIVE" \
     -exportOptionsPlist "$DISTRIBUTION/ExportOptions.plist" \
     -exportPath "$TRAVAIL/export" -allowProvisioningUpdates >"$TRAVAIL/export.log" 2>&1; then
  tail -n 30 "$TRAVAIL/export.log"
  erreur "L'export a échoué (journal complet : build/export.log)."
fi
APP="$TRAVAIL/export/$NOM_APP.app"
[[ -d "$APP" ]] || erreur "App exportée introuvable : $APP"

PLIST="$APP/Contents/Info.plist"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$PLIST")"
COMPILATION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$PLIST")"
EXECUTABLE="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$PLIST")"
info "Version $VERSION ($COMPILATION), architectures : $(lipo -archs "$APP/Contents/MacOS/$EXECUTABLE")"

codesign --verify --deep --strict "$APP" || erreur "Signature de l'app invalide."
grep -q "flags=.*runtime" <<<"$(codesign -dv "$APP" 2>&1)" || erreur "Hardened Runtime absent : la notarisation serait refusée."
info "Signature et Hardened Runtime vérifiés."

# ─── 2. Notarisation ─────────────────────────────────────────────────────────
# notariser FICHIER NOM_COURT DESCRIPTION
notariser() {
  local fichier="$1" court="$2" quoi="$3"
  local resultat="$TRAVAIL/notarisation-$court.json"
  etape "Notarisation $quoi par Apple (quelques minutes)"
  xcrun notarytool submit "$fichier" --keychain-profile "$PROFIL_NOTARISATION" \
    --wait --output-format json >"$resultat" 2>"$TRAVAIL/notarisation-$court.err" || true
  local statut identifiant
  statut="$(plutil -extract status raw -o - "$resultat" 2>/dev/null || echo "inconnu")"
  identifiant="$(plutil -extract id raw -o - "$resultat" 2>/dev/null || echo "")"
  if [[ "$statut" != "Accepted" ]]; then
    if [[ -n "$identifiant" ]]; then
      xcrun notarytool log "$identifiant" --keychain-profile "$PROFIL_NOTARISATION" \
        "$TRAVAIL/notarisation-$court.log" >/dev/null 2>&1 || true
    fi
    cat "$TRAVAIL/notarisation-$court.err" >&2 || true
    erreur "Notarisation refusée $quoi (statut : $statut). Détails : build/notarisation-$court.log"
  fi
  info "Acceptée par Apple (demande $identifiant)."
}

ditto -c -k --keepParent "$APP" "$TRAVAIL/app.zip"
notariser "$TRAVAIL/app.zip" "app" "de l'app"
xcrun stapler staple -q "$APP" || erreur "Agrafage du ticket sur l'app impossible."
info "Ticket agrafé sur l'app : elle s'ouvre même hors ligne."

# ─── 3. DMG mis en page ──────────────────────────────────────────────────────
etape "Fabrication du DMG"
NOM_DMG="OVER-Insomnie-$VERSION.dmg"
DMG="$SORTIE/$NOM_DMG"
PREPARATION="$TRAVAIL/dmg"
DMG_TRAVAIL="$TRAVAIL/travail.dmg"
mkdir -p "$PREPARATION/.fond"
ditto "$APP" "$PREPARATION/$NOM_APP.app"
ln -s /Applications "$PREPARATION/Applications"
tiffutil -cathidpicheck "$DISTRIBUTION/fond-dmg.png" "$DISTRIBUTION/fond-dmg@2x.png" \
  -out "$PREPARATION/.fond/fond.tiff" >/dev/null 2>&1 \
  || cp "$DISTRIBUTION/fond-dmg.png" "$PREPARATION/.fond/fond.tiff"

TAILLE_MO=$(( $(du -sm "$PREPARATION" | cut -f1) + 20 ))
hdiutil create -quiet -volname "$NOM_APP" -srcfolder "$PREPARATION" -fs HFS+ \
  -format UDRW -size "${TAILLE_MO}m" -ov "$DMG_TRAVAIL"
SORTIE_MONTAGE="$(hdiutil attach -readwrite -noverify -noautoopen "$DMG_TRAVAIL")"
PERIPHERIQUE="$(printf '%s\n' "$SORTIE_MONTAGE" | grep -E '^/dev/' | head -n 1 | awk '{print $1}')"
MONTAGE="$(printf '%s\n' "$SORTIE_MONTAGE" | grep -o '/Volumes/.*$' | head -n 1)"
[[ -n "$PERIPHERIQUE" && -d "$MONTAGE" ]] || erreur "Montage du DMG de travail impossible."
VOLUME="$(basename "$MONTAGE")"

# La mise en page passe par le Finder : macOS peut demander d'autoriser
# Terminal à contrôler le Finder (une fois). Refusé, le DMG reste valable,
# simplement sans fond ni placement des icônes.
if ! osascript >/dev/null 2>"$TRAVAIL/finder.err" <<FIN_SCRIPT
tell application "Finder"
  tell disk "$VOLUME"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set the bounds of container window to {200, 120, 860, 548}
    set vueIcones to the icon view options of container window
    set arrangement of vueIcones to not arranged
    set icon size of vueIcones to 128
    set text size of vueIcones to 13
    set background picture of vueIcones to file ".fond:fond.tiff"
    set position of item "$NOM_APP.app" of container window to {$POSITION_APP}
    set position of item "Applications" of container window to {$POSITION_APPLICATIONS}
    close
    open
    update without registering applications
    delay 2
    close
  end tell
end tell
FIN_SCRIPT
then
  avertir "Mise en page du Finder impossible ($(tr '\n' ' ' <"$TRAVAIL/finder.err")) : DMG sans fond."
fi
chmod -Rf go-w "$MONTAGE" || true
sync
for _ in 1 2 3 4 5; do
  if hdiutil detach "$PERIPHERIQUE" -quiet; then PERIPHERIQUE=""; break; fi
  sleep 2
done
[[ -z "$PERIPHERIQUE" ]] || { hdiutil detach "$PERIPHERIQUE" -force -quiet; PERIPHERIQUE=""; }

rm -f "$DMG"
hdiutil convert -quiet "$DMG_TRAVAIL" -format UDZO -imagekey zlib-level=9 -o "$DMG"
codesign --sign "$IDENTITE" --timestamp "$DMG"
info "DMG signé : $NOM_DMG"

# ─── 4. Notarisation du DMG et contrôles ─────────────────────────────────────
notariser "$DMG" "dmg" "du DMG"
xcrun stapler staple -q "$DMG" || erreur "Agrafage du ticket sur le DMG impossible."

etape "Contrôle Gatekeeper"
spctl --assess --type open --context context:primary-signature "$DMG" \
  || erreur "Gatekeeper refuse le DMG."
spctl --assess --type execute "$APP" || erreur "Gatekeeper refuse l'app."
xcrun stapler validate -q "$DMG" || erreur "Ticket du DMG illisible."
info "Gatekeeper accepte le DMG et l'app."

( cd "$SORTIE" && shasum -a 256 "$NOM_DMG" >"$NOM_DMG.sha256" )
EMPREINTE="$(cut -d ' ' -f 1 "$SORTIE/$NOM_DMG.sha256")"

etape "Terminé"
info "DMG      : dist/$NOM_DMG ($(du -h "$DMG" | cut -f1 | tr -d ' '))"
info "SHA-256  : $EMPREINTE"
info "Version  : $VERSION ($COMPILATION)"
