#!/bin/bash
# Désinstalle O.V.E.R. Insomnie : rétablit la veille, retire l'agent de secours,
# la règle sudoers et, avec --tout, les réglages et les journaux.
#   ./desinstaller.sh          garde réglages et journaux
#   ./desinstaller.sh --tout   supprime aussi réglages et journaux
set -uo pipefail

SUPPORT="$HOME/Library/Application Support/O.V.E.R. Insomnie"
JOURNAUX="$HOME/Library/Logs/O.V.E.R. Insomnie"
PLIST="$HOME/Library/LaunchAgents/fr.iaover.insomnie.secours.plist"
ETIQUETTE="fr.iaover.insomnie.secours"
SUDOERS="/etc/sudoers.d/over-insomnie"
tout=0
[[ "${1:-}" == "--tout" ]] && tout=1

echo "==> Fermeture de l'app (ce qui termine la session en cours)"
/usr/bin/osascript -e 'tell application id "fr.iaover.O-V-E-R--Insomnie" to quit' >/dev/null 2>&1 || true
for _ in $(seq 1 20); do
  /usr/bin/pgrep -x "O.V.E.R. Insomnie" >/dev/null 2>&1 || break
  sleep 1
done
if /usr/bin/pgrep -x "O.V.E.R. Insomnie" >/dev/null 2>&1; then
  echo "L'app est encore ouverte : laisse-la finir sa remise en ordre, puis relance ce script." >&2
  exit 1
fi

echo "==> Veille rétablie"
/usr/bin/sudo /usr/bin/pmset -a disablesleep 0

echo "==> Retrait de l'agent de secours"
/bin/launchctl bootout "gui/$(id -u)/$ETIQUETTE" >/dev/null 2>&1 || true
rm -f "$PLIST"

echo "==> Retrait de la règle sudoers (mot de passe demandé)"
/usr/bin/sudo rm -f "$SUDOERS"

if (( tout == 1 )); then
  echo "==> Suppression des réglages et des journaux"
  rm -rf "$SUPPORT" "$JOURNAUX"
else
  rm -f "$SUPPORT/secours.sh"
  echo "Réglages et journaux gardés dans :"
  echo "  $SUPPORT"
  echo "  $JOURNAUX"
fi

echo "Terminé. Tu peux mettre O.V.E.R. Insomnie.app à la corbeille."
