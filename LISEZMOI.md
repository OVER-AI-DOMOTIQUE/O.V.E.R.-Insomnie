# O.V.E.R. Insomnie : guide du développeur

Ce guide sert à développer, tester et publier l'app. Pour l'app elle-même
(installation, utilisation, confidentialité, licence), voir [README.md](README.md).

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
| Veille de l'écran | Réglages › Écran › 15 s, session de 5 min, ne rien toucher 20 s | L'écran passe à zéro en douceur, revient au premier geste |
| Vidéo | Pareil, avec une vidéo en lecture dans Safari | L'écran reste allumé |
| Batterie | Réglages › Batterie › un seuil juste sous la charge actuelle, chargeur débranché, session lancée | À ce seuil : notification, fin de session, Mac en veille |
| Démarrage refusé | Seuil au-dessus de la charge actuelle, chargeur débranché, lancer une session | Refusée, avec une notification |
| Mise à jour | Une fois la 0.2 publiée : version mise à 0.1 dans Xcode, ⌘R, Réglages › Mises à jour › Rechercher, puis Installer | La 0.2 publiée remplace la version lancée depuis Xcode et se rouvre (Réglages › Version : 0.2). Remettre ensuite 0.2 dans Xcode |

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

## Publier sur GitHub

À chaque version, une fois le DMG fabriqué :

```
git add -A
git commit -m "O.V.E.R. Insomnie <version>"
git push
```

Puis, sur la page Releases du dépôt › **Draft a new release** : tag `v<version>`,
titre `O.V.E.R. Insomnie <version>`, description, puis glisser
`dist/OVER-Insomnie-<version>.dmg` et son `.sha256` › **Publish release**.

Les mises à jour automatiques lisent cette release : dans les 24 h, chaque Mac
qui a l'app la propose. Pour qu'elle soit trouvée :

- le tag est le numéro de version, `v0.3` pour une app en 0.3 (Xcode ›
  cible › General › Version) ;
- le DMG garde le nom donné par `creer-dmg.sh` (`OVER-Insomnie-0.3.dmg`), avec
  son `.sha256` à côté ;
- la release n'est ni un brouillon ni une « pre-release » (celles-là ne sont
  jamais proposées : pratique pour tester).

La description de la release s'affiche dans la fenêtre « Installer
O.V.E.R. Insomnie 0.3 ? », coupée à 600 caractères : mettre l'essentiel en premier.

## Licences

Code sous licence PolyForm Noncommercial 1.0.0 : voir [LICENSE.md](LICENSE.md).
O.V.E.R. Insomnie est une recréation d'Insomnia (licence MIT) : voir [LICENCES-TIERS.md](LICENCES-TIERS.md).
