import Foundation

/// Le script de l'agent de secours, écrit dans Application Support par
/// l'app à chaque lancement. Il est lancé par launchd au démarrage de la
/// session puis toutes les 60 s, même si l'app a planté ou a été forcée à
/// quitter.
///
/// Il ne fait rien tant que la session est valide. Dès qu'elle est finie ou
/// absente et que le journal dit qu'il reste quelque chose à défaire, il
/// rétablit la veille, coupe l'Économie d'énergie que l'app avait activée et
/// relance les processus gelés après avoir vérifié leur identité. Il ne
/// touche jamais au son ni à la luminosité : seule l'app sait les remettre.
nonisolated enum ScriptSecours {
    static let contenu = #"""
#!/bin/bash
# Agent de secours d'O.V.E.R. Insomnie (écrit par l'app, ne pas modifier à la main).
set -uo pipefail
export LC_ALL=C TZ=UTC

SUPPORT="$HOME/Library/Application Support/O.V.E.R. Insomnie"
JOURNAUX="$HOME/Library/Logs/O.V.E.R. Insomnie"
SESSION="$SUPPORT/session.json"
ETAT="$SUPPORT/etat.json"
VERROU="$SUPPORT/.verrou"
HISTORIQUE="$JOURNAUX/insomnie.log"
PLUTIL=/usr/bin/plutil
PMSET=/usr/bin/pmset
SUDO=/usr/bin/sudo

mkdir -p "$SUPPORT" "$JOURNAUX"
noter() { printf '%s [%s] secours : %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$1" "$2" >> "$HISTORIQUE"; }

# Tout le travail se fait sous le verrou partagé avec l'app (flock).
if [[ "${1:-}" != "--sous-verrou" ]]; then
  /usr/bin/lockf -k -t 10 "$VERROU" /bin/bash "$0" --sous-verrou
  code=$?
  if (( code == 75 )); then
    noter erreur "verrou occupé depuis 10 s : rien n'a changé, nouvel essai dans une minute"
  fi
  exit "$code"
fi

lire() { "$PLUTIL" -extract "$2" raw -o - "$1" 2>/dev/null; }
vrai() { [[ "$(lire "$1" "$2" || true)" == "true" ]]; }

# 1. La session est-elle encore valide ?
etat_session=aucune
if [[ -f "$SESSION" ]]; then
  etat_session=illisible
  fin="$(lire "$SESSION" fin || true)"
  if [[ -n "$fin" ]]; then
    fin_s="$(date -j -u -f '%Y-%m-%dT%H:%M:%SZ' "$fin" +%s 2>/dev/null || true)"
    if [[ -n "$fin_s" ]]; then
      if (( fin_s > $(date -u +%s) )); then etat_session=valide; else etat_session=expiree; fi
    fi
  fi
fi
# 1 bis. Écran ou clavier laissés éteints alors que l'app ne tourne plus : seule
# l'app sait les rallumer. On la relance sans la mettre au premier plan ; à son
# lancement, elle remet tout en ordre.
if [[ -f "$ETAT" ]] && ! /usr/bin/pgrep -qf "O.V.E.R. Insomnie.app/Contents/MacOS/"; then
  for cle in luminositeEcranSauvee luminositeClavierSauvee; do
    if [[ -n "$(lire "$ETAT" "$cle" || true)" ]]; then
      noter info "$cle dans le journal et app arrêtée : relance d'O.V.E.R. Insomnie"
      /usr/bin/open -g -b fr.iaover.O-V-E-R--Insomnie >/dev/null 2>&1 || noter erreur "relance de l'app impossible"
      break
    fi
  done
fi
[[ "$etat_session" == valide ]] && exit 0

# 2. Que reste-t-il à défaire ?
if [[ ! -f "$ETAT" ]]; then
  [[ "$etat_session" == expiree ]] && rm -f "$SESSION"
  exit 0
fi
if ! "$PLUTIL" -convert json -o /dev/null "$ETAT" >/dev/null 2>&1; then
  noter erreur "etat.json est illisible : rien n'est défait, le fichier est gardé tel quel. Ouvre O.V.E.R. Insomnie."
  exit 1
fi

veille=false; economie=false; docker=false
vrai "$ETAT" veilleDesactiveeParNous && veille=true
vrai "$ETAT" economieActiveeParNous && economie=true
vrai "$ETAT" dockerGele && docker=true
nb_geles=0
while lire "$ETAT" "processusGeles.$nb_geles.pid" >/dev/null; do nb_geles=$((nb_geles + 1)); done
reste_app=0
for cle in volumeSauve sourdineSauvee luminositeEcranSauvee luminositeClavierSauvee reglageAutoClavierSauve; do
  lire "$ETAT" "$cle" >/dev/null && reste_app=1
done

if [[ "$veille" == false && "$economie" == false && "$docker" == false ]] && (( nb_geles == 0 && reste_app == 0 )); then
  [[ "$etat_session" == expiree ]] && rm -f "$SESSION"
  exit 0
fi

noter info "session $etat_session : remise en ordre à partir du journal"
echecs=0
change=0

nouvelle_veille=$veille
if [[ "$veille" == true ]]; then
  if "$SUDO" -n "$PMSET" -a disablesleep 0 >/dev/null 2>&1; then
    noter info "veille rétablie (pmset -a disablesleep 0)"
    nouvelle_veille=false; change=1
  else
    noter erreur "pmset -a disablesleep 0 a échoué (droits administrateur absents ?) : nouvel essai dans une minute"
    echecs=$((echecs + 1))
  fi
fi

nouvelle_economie=$economie
if [[ "$economie" == true ]]; then
  if "$SUDO" -n "$PMSET" -b lowpowermode 0 >/dev/null 2>&1; then
    noter info "Économie d'énergie coupée (pmset -b lowpowermode 0)"
    nouvelle_economie=false; change=1
  else
    noter erreur "pmset -b lowpowermode 0 a échoué : nouvel essai dans une minute"
    echecs=$((echecs + 1))
  fi
fi

# 3. Processus gelés : on ne relance que celui qu'on a gelé.
gardes=""
nb_gardes=0
garder() {
  if [[ -n "$gardes" ]]; then gardes="$gardes,$1"; else gardes="$1"; fi
  nb_gardes=$((nb_gardes + 1))
}
if (( nb_geles > 0 )); then
  boot_actuel="$(/usr/sbin/sysctl -n kern.bootsessionuuid 2>/dev/null || true)"
  for (( i = 0; i < nb_geles; i++ )); do
    entree="$("$PLUTIL" -extract "processusGeles.$i" json -o - "$ETAT" 2>/dev/null || true)"
    pid="$(lire "$ETAT" "processusGeles.$i.pid" || true)"
    debut="$(lire "$ETAT" "processusGeles.$i.demarrage" || true)"
    boot="$(lire "$ETAT" "processusGeles.$i.sessionDemarrage" || true)"
    if [[ ! "$pid" =~ ^[0-9]+$ ]]; then
      noter erreur "entrée $i sans pid valable : gardée, aucun signal"
      garder "$entree"; echecs=$((echecs + 1)); continue
    fi
    if [[ -z "$debut" || -z "$boot" || -z "$boot_actuel" ]]; then
      noter erreur "pid $pid sans identité vérifiable : gardé pour l'app, aucun signal"
      garder "$entree"; echecs=$((echecs + 1)); continue
    fi
    if [[ "$boot" != "$boot_actuel" ]]; then
      noter info "pid $pid date d'un démarrage précédent du Mac : effacé sans signal"
      change=1; continue
    fi
    ligne="$(/bin/ps -o lstart=,stat= -p "$pid" 2>/dev/null || true)"
    if [[ -z "$ligne" ]]; then
      noter info "pid $pid a disparu : effacé"
      change=1; continue
    fi
    read -r jour mois jour_mois heure annee stat _ <<< "$ligne"
    debut_ps="$(date -j -u -f '%a %b %d %H:%M:%S %Y' "$jour $mois $jour_mois $heure $annee" +%s 2>/dev/null || true)"
    if [[ "$debut_ps" != "$debut" ]]; then
      noter info "pid $pid n'est plus le processus gelé (démarrage $debut_ps au lieu de $debut) : effacé sans signal"
      change=1; continue
    fi
    if [[ "$stat" != T* ]]; then
      noter info "pid $pid tourne déjà : effacé"
      change=1; continue
    fi
    if /bin/kill -CONT "$pid" 2>/dev/null; then
      noter info "pid $pid relancé (SIGCONT)"
      change=1
    else
      noter erreur "SIGCONT vers le pid $pid a échoué : gardé, nouvel essai dans une minute"
      garder "$entree"; echecs=$((echecs + 1))
    fi
  done
fi

nouveau_docker=$docker
if [[ "$docker" == true ]] && (( nb_gardes == 0 )); then
  nouveau_docker=false; change=1
fi

if (( reste_app == 1 )); then
  noter erreur "son ou luminosité sauvegardés : seule l'app peut les remettre, elle vient d'être relancée."
  echecs=$((echecs + 1))
fi

# 4. Republier le journal, en une seule fois.
if (( change == 1 )); then
  temporaire="$SUPPORT/.etat.json.secours.$$"
  ok=1
  cp "$ETAT" "$temporaire" || ok=0
  (( ok )) && { "$PLUTIL" -replace veilleDesactiveeParNous -bool "$nouvelle_veille" "$temporaire" >/dev/null 2>&1 || ok=0; }
  (( ok )) && { "$PLUTIL" -replace economieActiveeParNous -bool "$nouvelle_economie" "$temporaire" >/dev/null 2>&1 || ok=0; }
  (( ok )) && { "$PLUTIL" -replace dockerGele -bool "$nouveau_docker" "$temporaire" >/dev/null 2>&1 || ok=0; }
  (( ok )) && { "$PLUTIL" -replace processusGeles -json "[$gardes]" "$temporaire" >/dev/null 2>&1 || ok=0; }
  (( ok )) && { "$PLUTIL" -convert json "$temporaire" >/dev/null 2>&1 || ok=0; }
  (( ok )) && { [[ "$(head -c 1 "$temporaire")" == "{" ]] || ok=0; }
  (( ok )) && { mv -f "$temporaire" "$ETAT" || ok=0; }
  if (( ! ok )); then
    rm -f "$temporaire"
    noter erreur "journal mis à jour impossible à publier : l'ancien est gardé, nouvel essai dans une minute"
    exit 1
  fi
fi

if (( echecs > 0 )); then
  noter erreur "$echecs élément(s) encore dans le journal : nouvel essai dans une minute"
  exit 1
fi
[[ "$etat_session" != illisible ]] && rm -f "$SESSION"
noter info "journal vide : tout est rétabli"
exit 0
"""#
}
