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

## Licences

Code sous licence PolyForm Noncommercial 1.0.0 : voir [LICENSE.md](LICENSE.md).
O.V.E.R. Insomnie est une recréation d'Insomnia (licence MIT) : voir [LICENCES-TIERS.md](LICENCES-TIERS.md).
