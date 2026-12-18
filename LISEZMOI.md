# O.V.E.R. Insomnie, version 0.1

Garde le Mac éveillé pendant une durée choisie, capot ouvert ou fermé. Tant
que la veille est désactivée, la connexion Internet (câble ou Wi-Fi) reste
active et les apps continuent de tourner.

App gratuite pour macOS 15 ou plus récent, Intel et puce Apple. Elle est
distribuée en DMG signé et notarisé par Apple, hors App Store : le Mac App
Store interdit les droits administrateur, et sans eux aucune app ne peut
garder un Mac éveillé capot fermé.

## Installer

1. Ouvre `OVER-Insomnie-0.1.dmg` et glisse l'app dans le dossier Applications.
2. Lance-la : l'œil O.V.E.R. apparaît dans la barre des menus.
3. Au premier lancement, l'app explique pourquoi elle a besoin des droits
   administrateur, puis macOS demande ton mot de passe une seule fois.

## Utiliser

- **Clic sur le logo** : les pastilles Jours · Heures · Minutes sortent du logo.
  - Survole une pastille pour la choisir, ou clique dessus.
  - Tape un nombre (il remplace la valeur), ou tourne la molette : 1 jour, 1 heure ou 5 minutes par cran.
  - Tab ou J, H, M pour changer de pastille, Échap pour fermer.
  - Entrée ou le bouton ✓ pour lancer. Sans rien taper : 4 h.
- **Pendant une session** : l'œil est ouvert et le temps restant s'affiche à côté.
  - Clic sur le temps restant pour prolonger.
  - Appui maintenu sur le petit rond pour arrêter.
- **Capot fermé** : le clavier s'éteint, puis revient comme avant à l'ouverture (réglable).
- **Clic droit** : état, Réglages, Quitter.
- Notifications à la fin, et 5 minutes avant.

## Sécurité

- Veille désactivée avec `pmset -a disablesleep 1`, puis rétablie à la fin.
- Chaque changement est noté sur le disque avant d'être fait, et défait à partir de ce journal.
- Un agent de secours rétablit la veille si l'app plante. L'app remet tout en ordre à chaque lancement.

**Pas encore dans cette version :**

- Lot 6 (fin) : écran éteint capot fermé.
- Lot 7 : gel des apps inutiles.
- Lot 8 : seuils de batterie et de chaleur. **La session ne s'arrête pas encore quand la batterie baisse : branche le chargeur capot fermé, et ne range pas le Mac dans un sac pendant une session.**
- Lot 9 : partage de connexion de secours.

## Désinstaller

```
./desinstaller.sh          # garde réglages et journaux
./desinstaller.sh --tout   # supprime aussi réglages et journaux
```

Puis mets l'app à la corbeille.

## Fichiers créés sur le Mac

- `~/Library/Application Support/O.V.E.R. Insomnie/` : session.json, etat.json, reglages.json, secours.sh, .verrou
- `~/Library/Logs/O.V.E.R. Insomnie/insomnie.log` (Réglages › Ouvrir le journal)
- `~/Library/LaunchAgents/fr.iaover.insomnie.secours.plist`
- `/etc/sudoers.d/over-insomnie` : laisse l'app lancer exactement 4 commandes sans mot de passe (`pmset -a disablesleep 1` et `0`, `pmset -b lowpowermode 1` et `0`)

## Développer

1. Ouvre `O.V.E.R. Insomnie.xcodeproj` dans Xcode 26.
2. Product › Run (⌘R).

Le projet vise macOS 15, Intel et puce Apple, sans bac à sable, avec
Hardened Runtime, sans icône dans le Dock. Le compilateur tourne en mode
Swift 5 avec l'isolation `MainActor` par défaut d'Xcode 26.

### Tester

| Test | Comment | Résultat attendu |
| --- | --- | --- |
| Droits | `sudo -n -l /usr/bin/pmset -a disablesleep 0` | La commande s'affiche sans mot de passe |
| Session courte | 2 dans Minutes, Entrée, puis `pmset -g \| grep SleepDisabled` | `SleepDisabled 1` pendant, absent ou 0 après |
| Clavier | Session de 5 min, capot fermé 5 s, puis ouvert | Clavier éteint capot fermé, revenu à l'ouverture |
| Quitter | Quitter pendant une session | Veille rétablie aussitôt |
| Arrêt forcé | Forcer à quitter dans le Moniteur d'activité | L'agent rétablit la veille moins de 60 s après la fin prévue |
| Capot fermé | Session de 10 min, Mac sur secteur, capot fermé 5 min | Mac toujours joignable (ping depuis le téléphone) |

## Publier un DMG

### Une seule fois

1. **Certificat Developer ID**, créé sur le site d'Apple (Xcode refuse parfois
   en croyant que tu n'es pas titulaire du compte) :
   1. Trousseaux d'accès › Assistant de certification › Demander un certificat
      à une autorité de certificat… : ton e-mail, ton nom, « Enregistrée sur le disque ».
   2. [developer.apple.com/account](https://developer.apple.com/account) ›
      Certificates › **+** › **Developer ID Application** › envoie le fichier
      `.certSigningRequest` › télécharge le `.cer`.
   3. Double-clique le `.cer` : il rejoint le trousseau avec sa clé privée.
   4. Vérifie : `security find-identity -v -p codesigning | grep "Developer ID"`.
2. **Profil de notarisation.** Crée un mot de passe pour app sur
   [account.apple.com](https://account.apple.com) (Connexion et sécurité ›
   Mots de passe pour app), puis dans Terminal :

   ```
   xcrun notarytool store-credentials "OVER-notarisation" --apple-id TON_APPLE_ID --team-id 75BTAGQ27G
   ```

   notarytool demande le mot de passe pour app et le garde dans le trousseau.

### À chaque version

1. Monte la version dans Xcode (cible › General › Version et Build).
2. Dans Terminal :

   ```
   cd ~/Desktop/"O.V.E.R. Insomnie"
   ./creer-dmg.sh
   ```

Le script compile en Release (Intel + puce Apple) et signe avec Developer ID.
Il fait notariser l'app par Apple et agrafe le ticket, fabrique le DMG mis en
page, le signe, le fait notariser à son tour, puis vérifie que Gatekeeper
l'accepte. Le résultat est dans `dist/` : `OVER-Insomnie-<version>.dmg` et son
empreinte `.sha256`. Compte 5 à 15 minutes, surtout pour les deux
notarisations.

La première fois, macOS peut demander d'autoriser Terminal à contrôler le
Finder : c'est pour poser le fond et placer les icônes dans la fenêtre du DMG.

Le fond du DMG vient de `Distribution/fond-dmg.svg`, dessiné par
`Distribution/construire_fond_dmg.py`.

## Licences

O.V.E.R. Insomnie est une recréation d'Insomnia (licence MIT) : voir `LICENCES-TIERS.md`.
