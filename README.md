<div align="center">

<img src="docs/medias/icone.png" alt="Icône d'O.V.E.R. Insomnie" width="132">

# O.V.E.R. Insomnie

**Votre Mac reste éveillé, capot ouvert ou fermé**

*Optimisation · Virtualisation · Évolutivité · Réactivité*

[![Version](https://img.shields.io/badge/version-0.2-5fd08a?style=flat-square)](https://github.com/OVER-AI-DOMOTIQUE/O.V.E.R.-Insomnie/releases/latest)
[![macOS](https://img.shields.io/badge/macOS-15%2B%20%C2%B7%20Intel%20et%20puce%20Apple-2f7a85?style=flat-square&logo=apple&logoColor=white)](#configuration-requise)
[![Licence](https://img.shields.io/badge/licence-PolyForm%20Noncommercial%201.0.0-d9b45f?style=flat-square)](LICENSE.md)
[![Capot fermé](https://img.shields.io/badge/capot-ferm%C3%A9%20ou%20ouvert-e23a4e?style=flat-square)](#fonctionnalités)

**[Télécharger](https://github.com/OVER-AI-DOMOTIQUE/O.V.E.R.-Insomnie/releases/latest)** · **[Site officiel](https://iaover.fr)** · **[Vidéo de présentation](https://raw.githubusercontent.com/OVER-AI-DOMOTIQUE/O.V.E.R.-Insomnie/main/docs/medias/presentation.mp4)**

<video src="https://raw.githubusercontent.com/OVER-AI-DOMOTIQUE/O.V.E.R.-Insomnie/main/docs/medias/presentation.mp4" poster="https://raw.githubusercontent.com/OVER-AI-DOMOTIQUE/O.V.E.R.-Insomnie/main/docs/medias/presentation-apercu.jpg" controls playsinline width="880">
  <a href="https://raw.githubusercontent.com/OVER-AI-DOMOTIQUE/O.V.E.R.-Insomnie/main/docs/medias/presentation.mp4"><img src="docs/medias/presentation-apercu.jpg" alt="Vidéo de présentation d'O.V.E.R. Insomnie (40 secondes) : cliquer pour la lancer" width="880"></a>
</video>

</div>

---

## Présentation

O.V.E.R. Insomnie garde votre Mac éveillé pendant la durée que vous choisissez, **même capot fermé**. Tant que la session dure, la mise en veille est désactivée : la connexion Internet reste active, en Wi-Fi comme en câble, et vos apps continuent de travailler (téléchargements, sauvegardes, rendus, assistants IA, serveurs…).

Elle vit tout entière dans la barre des menus, sous la forme de l'œil O.V.E.R. : fermé au repos, il s'ouvre quand le Mac est tenu éveillé. Pas d'icône dans le Dock, pas de fenêtre à garder ouverte.

À la fin de la session, la veille revient exactement comme avant, même si l'app a planté entre-temps.

## Fonctionnalités

<table>
  <tr>
    <td width="50%" valign="top">
      <h3>Une durée en un geste</h3>
      Un clic sur l'œil : les pastilles Jours · Heures · Minutes sortent du logo. Survolez une pastille pour la choisir, tournez la molette (1 jour, 1 heure ou 5 minutes par cran) ou tapez le nombre, puis Entrée ou ✓. Sans rien taper : 4 h.
    </td>
    <td width="50%" valign="top">
      <h3>Capot fermé, Mac éveillé</h3>
      La veille est désactivée par macOS lui-même (<code>pmset disablesleep</code>) : fermer le capot ne coupe plus ni le réseau ni les apps. Le rétroéclairage du clavier s'éteint capot fermé et revient comme avant à l'ouverture.
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <h3>Le temps qui reste, sous les yeux</h3>
      Le compte à rebours s'affiche à côté de l'œil. Un clic dessus pour prolonger, un appui maintenu sur le petit rond pour arrêter. Une notification 5 minutes avant la fin, puis à la fin.
    </td>
    <td width="50%" valign="top">
      <h3>Toujours remis en ordre</h3>
      Chaque changement est noté sur le disque avant d'être fait, puis défait à partir de ce journal. Si l'app plante, un agent de secours rétablit la veille dans la minute ; au lancement suivant, l'app remet tout en ordre.
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <h3>Discrète</h3>
      Rien que l'œil dans la barre des menus. Clic droit : l'état de la veille, les Réglages et Quitter. Elle peut se lancer avec votre session.
    </td>
    <td width="50%" valign="top">
      <h3>Signée, notarisée, à jour</h3>
      Une image disque signée « Developer ID » et notarisée par Apple : glissez l'app dans Applications, macOS l'ouvre sans avertissement. Ensuite, l'app propose elle-même chaque nouvelle version : un clic, elle vérifie la signature, s'installe et se relance. Application universelle, Intel et puce Apple.
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <h3>L'écran en veille, pas le Mac</h3>
      Pendant une session, après 30 secondes sans toucher la souris ni le clavier, la luminosité de l'écran passe à zéro ; elle revient au moindre geste. Le Mac reste éveillé, il économise juste l'écran, même capot ouvert. Délai réglable, en pause pendant une vidéo.
    </td>
    <td width="50%" valign="top">
      <h3>La batterie protégée</h3>
      Sur batterie, à 25 %, la session s'arrête et le Mac se met en veille. Une notification prévient 5 % avant, et aucune session ne démarre sous ce seuil sans le chargeur. Seuil réglable.
    </td>
  </tr>
</table>

## Installation

<img src="docs/medias/installer.jpg" alt="La fenêtre d'installation d'O.V.E.R. Insomnie : glisser l'app dans le dossier Applications" width="620">

1. Téléchargez **`OVER-Insomnie-0.2.dmg`** depuis la page [Releases](https://github.com/OVER-AI-DOMOTIQUE/O.V.E.R.-Insomnie/releases/latest) ou sur [iaover.fr](https://iaover.fr).
2. Ouvrez l'image disque et glissez **O.V.E.R. Insomnie** sur le dossier **Applications**.
3. Lancez l'app : l'œil apparaît dans la barre des menus. Au premier lancement, elle explique pourquoi elle a besoin des droits administrateur, puis macOS demande votre mot de passe **une seule fois**.

<details>
<summary>Vérifier l'image disque (empreinte SHA-256)</summary>

```bash
shasum -a 256 OVER-Insomnie-0.2.dmg
```

Le résultat doit être identique à l'empreinte indiquée sur la page de la release (fichier `OVER-Insomnie-0.2.dmg.sha256`).

</details>

## Configuration requise

| | Configuration |
|---|---|
| **Système** | macOS 15 Sequoia ou plus récent |
| **Processeur** | Mac Intel ou Mac à puce Apple (application universelle ; testée sur Mac Intel) |
| **Compte** | administrateur (le mot de passe est demandé une seule fois) |
| **Capot** | les fonctions « capot fermé » concernent les MacBook ; sur un Mac de bureau, l'app empêche simplement la veille |
| **Disque** | environ 2 Mo |

## Limites de la 0.2

- **Chaleur** : la session ne s'arrête pas encore quand le Mac chauffe. **Ne rangez pas le Mac dans un sac pendant une session.**
- **Écran et clavier** : leur luminosité passe par des fonctions internes de macOS ; si un Mac ne les propose pas, l'app le note dans son journal et les laisse tels quels. La veille de l'écran ne règle que l'écran intégré.
- **Pas sur le Mac App Store** : le Mac App Store interdit les droits administrateur, et sans eux aucune app ne peut garder un Mac éveillé capot fermé.

## Confidentialité et sécurité

- **Une seule connexion à Internet, pour les mises à jour** : une fois par jour, l'app demande à GitHub (`api.github.com`) le numéro de la dernière version. GitHub voit alors votre adresse IP, comme pour toute visite d'une page ; rien d'autre n'est envoyé. Aucune télémétrie, aucune publicité, aucun compte. Désactivable dans Réglages › Mises à jour.
- **Mises à jour vérifiées** : avant d'installer, l'app contrôle l'empreinte SHA-256 du DMG, puis que la nouvelle version est signée par l'équipe Apple d'O.V.E.R. (`75BTAGQ27G`) et notarisée par Apple. Sinon, rien n'est changé. Jamais d'installation pendant une session, ni sans votre clic.
- **Exactement 4 commandes administrateur** : une règle `/etc/sudoers.d/over-insomnie` permet à l'app de lancer, sans redemander le mot de passe, `pmset -a disablesleep 1` et `0` (veille) et `pmset -b lowpowermode 1` et `0` (Économie d'énergie), et rien d'autre. Comme l'app le dit avant l'installation, tout programme lancé sous votre compte peut aussi utiliser ces 4 commandes.
- **Fichiers créés sur le Mac** :
  - `~/Library/Application Support/O.V.E.R. Insomnie/` : session, journal des changements, réglages, script de secours, et `MisesAJour/` le temps d'une installation
  - `~/Library/Logs/O.V.E.R. Insomnie/insomnie.log` (Réglages ▸ Ouvrir le journal)
  - `~/Library/LaunchAgents/fr.iaover.insomnie.secours.plist` (l'agent de secours)
  - `/etc/sudoers.d/over-insomnie`

## Désinstaller

Téléchargez [`desinstaller.sh`](desinstaller.sh) depuis ce dépôt, puis dans Terminal :

```bash
bash desinstaller.sh          # garde réglages et journaux
bash desinstaller.sh --tout   # supprime aussi réglages et journaux
```

Le script ferme l'app (ce qui termine la session en cours), rétablit la veille, puis retire l'agent de secours et la règle sudoers (mot de passe demandé). Mettez ensuite l'app à la corbeille.

## Pour les développeurs

### Structure du projet

| Chemin | Rôle |
|---|---|
| `O.V.E.R. Insomnie/App/` | le point d'entrée de l'app et le lancement (droits, réconciliation, capot) |
| `O.V.E.R. Insomnie/Coeur/` | le gestionnaire de session, les appels à `pmset`, le verrou, l'agent et le script de secours |
| `O.V.E.R. Insomnie/Modele/` | la session, le journal des changements, les réglages |
| `O.V.E.R. Insomnie/Interface/` | la barre des menus : l'œil animé, les pastilles, le compte à rebours, les réglages |
| `O.V.E.R. Insomnie/Systeme/` | l'installation des droits, les notifications, le capot, la batterie, la luminosité de l'écran et du clavier, les mises à jour |
| `O.V.E.R. Insomnie/Stockage/` | les chemins et l'écriture des fichiers JSON |
| `Distribution/` | les réglages d'export et le fond de la fenêtre du DMG |
| `creer-dmg.sh` | compilation, signature, notarisation et DMG |
| `desinstaller.sh` | la désinstallation |

### Lancer depuis les sources

Ouvrez `O.V.E.R. Insomnie.xcodeproj` dans Xcode 26, puis Product ▸ Run (⌘R). Le projet vise macOS 15, sans bac à sable, avec Hardened Runtime ; il compile en mode Swift 5 avec l'isolation `MainActor` par défaut.

### Fabriquer l'installeur DMG

Il faut une fois un certificat « Developer ID Application » et un profil de notarisation (`xcrun notarytool store-credentials`), détaillés dans [`LISEZMOI.md`](LISEZMOI.md). Puis :

```bash
./creer-dmg.sh
```

Le script compile en Release (Intel et puce Apple), signe avec Developer ID, fait notariser l'app, fabrique l'image disque mise en page, la fait notariser à son tour, puis vérifie le résultat avec Gatekeeper. Le DMG et son empreinte SHA-256 arrivent dans `dist/`.

## Composants et licences tierces

| Composant | Licence |
|---|---|
| [Insomnia](https://github.com/krishhgg/Insomnia) de Krish Garg : conception et fonctionnement repris et adaptés | MIT (texte complet dans [`LICENCES-TIERS.md`](LICENCES-TIERS.md)) |
| Police [Fira Sans](https://github.com/mozilla/Fira) : textes du fond de la fenêtre du DMG, rendus en image (police non incluse) | SIL Open Font License 1.1 |

## Licence

Le code d'O.V.E.R. Insomnie est publié sous la licence **[PolyForm Noncommercial 1.0.0](LICENSE.md)** :

- ✅ utiliser, étudier, modifier et partager le code pour tout usage **non commercial** (usage personnel, loisirs, apprentissage, recherche, associations, enseignement) ;
- ❌ le vendre ou l'utiliser dans un but commercial, sans l'accord écrit de l'auteur ;
- toute copie doit garder les fichiers [LICENSE.md](LICENSE.md) et [LICENCES-TIERS.md](LICENCES-TIERS.md), avec leurs mentions d'auteur.

**Le nom « O.V.E.R. », le logo, l'icône et les illustrations sont la propriété exclusive de l'auteur.** Ils ne sont pas couverts par cette licence et ne peuvent servir ni à la publicité, ni à la vente, ni sur des produits ou des objets, ni à présenter un autre projet, sans son accord écrit. Une version modifiée qui est partagée doit les retirer. Le texte officiel de la licence fait foi.

## Auteur

<img src="docs/medias/icone.png" alt="" width="40" align="left">

Créé par **Jessy Freytag** · [iaover.fr](https://iaover.fr) · de la famille [O.V.E.R. AI](https://github.com/OVER-AI-DOMOTIQUE/O.V.E.R.-Macos)

© 2026 Jessy Freytag. Nom, logo, icône et illustrations : tous droits réservés.
