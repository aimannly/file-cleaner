<h1 align="center">File Cleaner</h1>

<p align="center">
  <strong>Un nettoyeur de fichiers inutiles Windows sûr et transparent, avec une interface terminal.</strong>
</p>

<p align="center">
  <a href="https://github.com/aimannly/file-cleaner/actions/workflows/ci.yml"><img src="https://github.com/aimannly/file-cleaner/actions/workflows/ci.yml/badge.svg?branch=main" alt="Statut CI"></a>
  <a href="https://github.com/aimannly/file-cleaner/releases/latest"><img src="https://img.shields.io/github/v/release/aimannly/file-cleaner?display_name=tag" alt="Dernière version"></a>
  <a href="https://github.com/aimannly/file-cleaner/releases/tag/v1.2.4"><img src="https://img.shields.io/badge/version-1.2.4-blue.svg" alt="Version 1.2.4"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue.svg" alt="Licence MIT"></a>
  <a href="pyproject.toml"><img src="https://img.shields.io/badge/python-3.12%2B-blue.svg" alt="Python 3.12 ou plus récent"></a>
  <img src="https://img.shields.io/badge/platform-Windows-0078D6.svg" alt="Windows">
</p>

<p align="center">
  <a href="README.md">English</a> ·
  <a href="README.id.md">Bahasa Indonesia</a> ·
  <a href="README.vi.md">Tiếng Việt</a> ·
  <strong>Français</strong> ·
  <a href="README.es.md">Español</a> ·
  <a href="README.ko.md">한국어</a>
</p>

<p align="center">
  <img src="images/01-main-100x30.png" alt="Écran principal de File Cleaner" width="900">
</p>

File Cleaner est un outil de nettoyage Windows construit avec Python et
[Textual](https://textual.textualize.io/). Il supprime les fichiers temporaires,
les caches et les journaux ; désinstalle des programmes via des commandes
validées ; nettoie les résidus laissés par les désinstalleurs ; et détecte les
services et tâches planifiées orphelins. Chaque action destructive est encadrée
par un dry-run, une confirmation explicite, des points de restauration système
et des rapports qui ne présentent jamais un échec comme une réussite.

> [!WARNING]
> File Cleaner supprime définitivement des fichiers et des clés de registre.
> Commencez par un dry-run, lisez attentivement le résumé et conservez des
> sauvegardes de tout élément important.

## Table des matières

- [Ce qui est nouveau dans la v1.2.4](#ce-qui-est-nouveau-dans-la-v124)
- [Fonctionnalités](#fonctionnalités)
- [Captures d'écran](#captures-décran)
- [Prérequis](#prérequis)
- [Installation](#installation)
  - [Exécutable autonome](#exécutable-autonome)
  - [Depuis les sources](#depuis-les-sources)
- [Utilisation](#utilisation)
- [Raccourcis clavier](#raccourcis-clavier)
- [Déroulement du nettoyage](#déroulement-du-nettoyage)
- [Programmes, résidus et services orphelins](#programmes-résidus-et-services-orphelins)
- [Modèle de sécurité](#modèle-de-sécurité)
- [Rapports](#rapports)
- [Créer un exécutable autonome](#créer-un-exécutable-autonome)
- [Développement](#développement)
- [Organisation du projet](#organisation-du-projet)
- [Limitations](#limitations)
- [Contribution](#contribution)
- [Licence](#licence)

## Ce qui est nouveau dans la v1.2.4

La version 1.2.4 est une mise à jour de renforcement de la sécurité :

- **Catroot2 s'arrête si le service ne peut pas être arrêté.** Si `cryptsvc`
  existe mais ne peut être ni arrêté ni interrogé, le renommage de `catroot2`
  est annulé avec une erreur claire ; les services arrêtés pendant l'exécution
  sont tout de même redémarrés.
- **La suppression du cache Explorer est fail-closed.** Si Explorer est en cours
  d'exécution et ne peut pas être fermé, aucun fichier de cache n'est supprimé ;
  l'option échoue au lieu de produire un résultat partiel.
- **Les runtimes PyInstaller imbriqués sont protégés.** Le bundle `_MEIPASS` en
  cours d'exécution est vérifié à chaque nœud de la suppression récursive, afin
  qu'un dossier `_MEI...` imbriqué sous la cible ne soit jamais supprimé.
- **Moins de faux positifs d'orphelins.** Les services et tâches ne sont
  considérés comme orphelins que lorsque leur exécutable est réellement absent ;
  les erreurs d'accès, les lecteurs hors ligne et les variables propres au compte
  non résolues sont ignorés comme non vérifiables au lieu d'être proposés à la
  suppression.
- **Les racines système ne sont pas des cibles du catalogue.** Les
  correspondances exactes pour Windows, Program Files et ProgramData sont
  rejetées par `check_catalog_target()` ; les sous-dossiers légitimes restent
  autorisés.
- **Documentation clarifiée des dossiers de profil.** Les règles des dossiers
  personnalisés pour les sous-dossiers de profil sont désormais documentées
  précisément ; le comportement est inchangé.

L'exécutable autonome et l'archive de version sont construits à partir du tag
`v1.2.4`, et l'archive ne contient que `FileCleaner.exe`.

## Fonctionnalités

**Nettoyage**

- **52 cibles vérifiées réparties en 8 catégories**, avec 4 préréglages pour les
  cas courants.
- **Dry-run en premier.** Appuyez sur `D` pour voir exactement ce qui serait
  supprimé sans toucher au moindre fichier.
- **Aucune suppression accidentelle.** Une exécution réelle exige un
  acquittement explicite, et les options avancées demandent un jeton de
  confirmation saisi au clavier.
- **Points de restauration système** créés et vérifiés avant toute opération
  destructive. En cas d'échec, le nettoyage s'arrête sauf si vous acceptez
  explicitement le risque.
- **Dossiers personnalisés validés.** Chemins absolus uniquement, sans
  caractères génériques, sans `..`, sans chemins UNC, sans dossiers système ou de
  profil protégés et sans chaînes de junctions/symlinks.
- **Profils de sélection** enregistrant et restaurant votre sélection ; les
  dossiers sont revalidés au chargement d'un profil.
- **Analyse de taille en lecture seule** avant une exécution, avec les variations
  d'espace libre dans les résultats.
- **Rapports honnêtes** en TXT, CSV, JSON et HTML autonome.

**Programmes, résidus et orphelins**

- **Navigateur de programmes installés** (`U`) pour les entrées de registre et
  Appx, avec filtre, actualisation et aperçu de désinstallation en dry-run.
- **Commandes de désinstallation validées.** `UninstallString` est analysé en
  vecteur d'arguments selon les règles de citation Windows — sans shell — et les
  commandes MSI sont normalisées en `msiexec /x {GUID}`.
- **Nettoyage des résidus** après une désinstallation : dossiers d'installation
  et clé de registre de désinstallation, avec sauvegarde `.reg` avant toute
  suppression de clé.
- **Écrasement en 3 passes au mieux** pour les fichiers résiduels, avec ses
  limites indiquées dans l'interface.
- **Suppression au prochain redémarrage** via `MoveFileExW` pour les fichiers
  encore verrouillés.
- **Services et tâches orphelins** (`O`) : services et tâches planifiées dont
  l'exécutable cible est réellement absent, nettoyés avec sauvegardes
  `.reg`/`.xml` et vérification après suppression. Les cibles non vérifiables
  sont ignorées.
- **Sauvegarde avant suppression.** Chaque étape destructive exporte d'abord sa
  clé de registre ou le XML de la tâche, et annule toute l'opération avant la
  première suppression si une sauvegarde échoue.

**Interface terminal**

- **Thèmes** avec aperçu en direct.
- **Interface en indonésien et en anglais** (`L`).
- **Aide contextuelle** (`?`) listant tous les raccourcis.
- **Garde de taille minimale** avec un message lisible en dessous de 60x20
  cellules.

## Captures d'écran

| Principal (100x30) | Sélecteur de thème | Dossiers personnalisés |
| --- | --- | --- |
| ![Écran principal](images/01-main-100x30.png) | ![Sélecteur de thème](images/02-theme-picker-100x30.png) | ![Dossiers personnalisés](images/03-custom-folders-100x30.png) |

| Résumé dry-run | Confirmation d'exécution active | Principal (60x20) | Trop petit (50x16) |
| --- | --- | --- | --- |
| ![Résumé dry-run](images/04-run-summary-100x30.png) | ![Confirmation d'exécution active](images/05-active-confirm-100x30.png) | ![Principal en 60x20](images/06-main-60x20.png) | ![Terminal trop petit](images/07-too-small-50x16.png) |

## Prérequis

- Windows 10 ou 11.
- Un terminal d'au moins 60x20 cellules ; l'interface affiche un message
  bloquant en dessous de cette taille.
- **Exécutable autonome :** aucune installation de Python requise.
- **Depuis les sources :** Python 3.12 ou plus récent et `textual` (installé
  automatiquement).
- **Droits administrateur** recommandés pour les cibles système, les
  désinstallations de programmes et le nettoyage des services/tâches. File
  Cleaner ne demande jamais d'élévation lui-même ; il signale une erreur à la
  place.
- PyInstaller 6.22 ou plus récent, uniquement pour créer l'exécutable.

## Installation

### Exécutable autonome

1. Ouvrez la [version v1.2.4](https://github.com/aimannly/file-cleaner/releases/tag/v1.2.4)
   (ou la [dernière version](https://github.com/aimannly/file-cleaner/releases/latest)).
2. Téléchargez `FileCleaner-windows-x64.zip` et extrayez `FileCleaner.exe`.
3. Lancez-le depuis Windows Terminal, PowerShell ou un autre terminal.

La version actuelle est v1.2.4 ; exécutez `FileCleaner.exe --version` pour le
confirmer. L'archive ne contient que l'exécutable (environ 14 Mo). Il n'est pas
signé, Windows SmartScreen peut donc avertir au premier lancement : choisissez
**More info → Run anyway**.

### Depuis les sources

```powershell
git clone https://github.com/aimannly/file-cleaner.git
cd file-cleaner
python -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install -e ".[dev]"
```

`textual` est la seule dépendance d'exécution ; `pytest` est installé via
l'extra `dev`.

## Utilisation

```powershell
python app.py
# ou, après avoir installé le package :
file-cleaner
# ou :
python -m filecleaner
```

Les préférences (langue, thème, profils enregistrés) sont stockées dans
`%LOCALAPPDATA%\FileCleaner\prefs.json`. Les rapports et les sauvegardes de
registre/tâches sont écrits sous `%LOCALAPPDATA%\FileCleaner\reports`.

## Raccourcis clavier

**Écran principal**

| Touche | Action |
| --- | --- |
| `Up` / `Down` | Se déplacer dans la liste active |
| `Tab` | Changer de volet |
| `Space` / `Enter` | Cocher/décocher l'option sélectionnée |
| `P` | Appliquer un préréglage de sélection |
| `M` | Profils de sélection (appliquer, enregistrer, supprimer) |
| `U` | Programmes installés |
| `O` | Services et tâches orphelins |
| `L` | Changer de langue (indonésien / anglais) |
| `T` | Choisir un thème (aperçu en direct) |
| `A` | Ajouter un dossier personnalisé |
| `Del` | Supprimer le dossier personnalisé sélectionné |
| `D` | Vérifier et lancer un **dry-run** |
| `R` | Vérifier et lancer une **exécution réelle** |
| `?` | Aide (fermer avec `Esc`, `?` ou `Q`) |
| `Q` | Quitter |
| `Esc` | Retour / annuler |

**Résumé et résultats d'exécution**

| Touche | Action |
| --- | --- |
| `S` | Analyser la taille (lecture seule) avant exécution |
| `Enter` | Démarrer ou continuer après une boîte de dialogue |
| `O` | Ouvrir le dossier des rapports après une exécution terminée |
| `?` | Aide |

**Programmes installés**

| Touche | Action |
| --- | --- |
| `Enter` | Ouvrir l'aperçu de désinstallation du programme sélectionné |
| `F` | Activer le filtre nom/éditeur |
| `R` | Réanalyser les programmes installés |
| `Esc` | Retour |
| `?` | Aide |

Rien ne s'exécute dans l'aperçu de désinstallation avant confirmation. Après une
désinstallation réussie, appuyez sur `L` pour rechercher les résidus.

**Résidus de programmes**

| Touche | Action |
| --- | --- |
| `Space` | Sélectionner ou désélectionner un élément |
| `X` | Activer/désactiver l'écrasement en 3 passes pour le dossier sélectionné |
| `B` | Planifier la suppression des fichiers sélectionnés au prochain redémarrage |
| `D` | Supprimer les éléments sélectionnés |
| `R` | Réanalyser |
| `Esc` | Retour |
| `?` | Aide |

**Services et tâches orphelins**

| Touche | Action |
| --- | --- |
| `Space` | Sélectionner ou désélectionner un élément |
| `D` | Supprimer les services/tâches sélectionnés |
| `R` | Réanalyser |
| `Esc` | Retour |
| `?` | Aide |

Le pied de l'écran principal affiche l'espace libre du lecteur système. Le
résumé d'exécution ajoute les lecteurs contenant des dossiers personnalisés, et
les résultats affichent l'instantané avant/après ainsi que la variation d'espace
libre.

## Déroulement du nettoyage

1. Sélectionnez des options du catalogue et/ou ajoutez des dossiers
   personnalisés.
2. Appuyez sur `D` pour prévisualiser. Le dry-run indique ce qui serait supprimé
   sans rien supprimer.
3. Appuyez sur `R` pour une exécution réelle. Vous devez confirmer
   l'avertissement de suppression permanente.
4. Si des options avancées sont sélectionnées, saisissez le jeton de confirmation
   demandé.
5. Un point de restauration système est créé et vérifié avant la suppression. En
   cas d'échec, le nettoyage s'arrête sauf si vous acceptez explicitement de
   continuer sans.
6. Si une option nécessite l'arrêt d'un service, celui-ci a lieu juste avant sa
   suppression. Un service qui ne peut pas être arrêté fait échouer l'option sans
   toucher à ses fichiers, et les services déjà arrêtés sont redémarrés.
7. Les résultats et rapports s'affichent à la fin de l'exécution.

Les dossiers personnalisés suppriment le **contenu** du dossier, pas le dossier
lui-même. Un dossier de premier niveau comme `D:\Temp` exige un acquittement
supplémentaire. Les dossiers personnalisés ne persistent que pour la session en
cours, sauf si vous enregistrez la sélection comme profil avec `M`.

## Programmes, résidus et services orphelins

### Programmes installés

Appuyez sur `U` pour parcourir ce que rapportent le registre et Appx. Les entrées
de registre ouvrent un aperçu dry-run avec la commande analysée, l'éditeur, la
version, la taille et le chemin d'installation. Les commandes MSI sont affichées
sous la forme `msiexec /x {GUID}`. Le désinstalleur ne s'exécute qu'après
confirmation explicite, et un point de restauration système est tenté d'abord ;
en cas d'échec, vous êtes interrogé avant de continuer.

Une fois le désinstalleur terminé, File Cleaner vérifie si l'entrée de registre
est toujours présente et rapporte honnêtement le code de sortie, y compris les
codes signalant un redémarrage Windows requis (3010 et 1641). La suppression Appx
n'est pas encore disponible ; les entrées Appx sont listées à titre informatif.

### Résidus de programmes

Après une désinstallation réussie, appuyez sur `L` pour analyser le dossier
d'installation et la clé de registre de désinstallation laissés par le
programme. Sélectionnez ce que vous souhaitez supprimer, puis :

- `X` active **l'écrasement en 3 passes** pour les éléments de type dossier.
  L'écrasement réécrit et vide les tampons de chaque fichier avant de le
  supprimer, mais ne garantit pas l'effacement physique sur les SSD, les systèmes
  de fichiers copy-on-write ou les caches de journalisation/contrôleur.
- `B` planifie des fichiers ordinaires pour suppression au prochain redémarrage
  avec `MoveFileExW`. Les dossiers et clés de registre ne peuvent pas être
  planifiés ainsi.
- `D` supprime les éléments sélectionnés. Chaque clé de registre sélectionnée est
  d'abord exportée dans un fichier `.reg` ; si une sauvegarde ou une revalidation
  échoue, **rien n'est supprimé**. Un point de restauration est tenté avant la
  suppression.

### Services et tâches orphelins

Appuyez sur `O` pour analyser les services et tâches planifiées dont
l'exécutable cible (ou, pour les services `svchost` partagés, la DLL de service)
est réellement absent. L'analyse est en lecture seule. Les cibles non
vérifiables — erreurs d'accès, lecteurs hors ligne ou variables propres au
compte non résolues — sont ignorées au lieu d'être listées comme orphelines.

Les éléments sélectionnés sont sauvegardés avant suppression : export `.reg`
pour une clé de service et XML de tâche pour une tâche planifiée. Si une
sauvegarde échoue, aucun élément n'est supprimé. Les services sont supprimés avec
`sc.exe delete`, les tâches avec `schtasks /Delete /F`, et le résultat est vérifié
ensuite. Les sauvegardes XML de tâches sont en UTF-16 avec BOM, le format accepté
par le Planificateur de tâches via `schtasks /Create /XML`.

La suppression de services et de tâches nécessite un terminal élevé. Sans cela,
File Cleaner affiche un avertissement et signale l'échec au lieu de prétendre
réussir.

## Modèle de sécurité

- Le dry-run est en lecture seule.
- Une exécution réelle exige un acquittement explicite.
- Les options avancées exigent un jeton de confirmation saisi au clavier.
- La création d'un point de restauration système est tentée et vérifiée avant
  suppression.
- Les clés de registre et le XML des tâches sont exportés avant suppression, et
  une sauvegarde échouée annule toute l'opération avant toute suppression.
- L'application ne déclenche jamais d'invite d'élévation/UAC. Les options
  nécessitant des droits administrateur échouent avec une erreur au lieu de
  prétendre silencieusement réussir.
- Un arrêt de service échoué ignore la suppression de cette option et redémarre
  les services déjà arrêtés ; un service absent n'est qu'un avertissement.
- Les points d'analyse (junctions/symlinks) sont supprimés en tant que liens et
  jamais suivis, afin de ne pas rediriger une suppression ailleurs.
- La suppression récursive vérifie chaque nœud par rapport au runtime PyInstaller
  en cours d'exécution, empêchant l'application de supprimer ses propres fichiers
  actifs.
- Les racines exactes Windows, Program Files et ProgramData sont rejetées comme
  cibles du catalogue ; les sous-dossiers valides restent autorisés.
- Les fichiers en lecture seule bénéficient d'une nouvelle tentative de
  permission, comme `-Force` dans PowerShell.
- Les chemins de dossiers fournis par l'utilisateur ne sont jamais interpolés
  dans une commande shell.
- Les tests utilisent des dossiers temporaires et de faux fournisseurs
  système/service/restauration ; ils ne suppriment jamais de vraies données
  utilisateur.

Certaines cibles du catalogue peuvent signaler `Access is denied` lorsque
l'application n'est pas élevée (par exemple `C:\Windows\Prefetch`). C'est normal
et signalé comme un échec, pas comme une cible vide.

## Rapports

Chaque exécution de nettoyage terminée écrit des rapports UTF-8 `.txt`, `.csv`,
`.json` et `.html` dans le dossier des rapports. Le rapport HTML est autonome
avec du CSS intégré et sans scripts, et chaque valeur dynamique est échappée en
HTML. Appuyez sur `O` sur l'écran de résultat pour ouvrir le dossier des
rapports.

Un échec d'écriture de rapport est affiché sur l'écran de résultat mais ne cache
jamais les résultats du nettoyage. Les cibles échouées, les cibles ignorées et
les problèmes de point de restauration sont consignés honnêtement au lieu d'être
présentés comme des réussites.

## Créer un exécutable autonome

PyInstaller est optionnel et uniquement nécessaire pour la version autonome :

```powershell
python -m pip install -e ".[build]"
.\build.ps1
```

`build.ps1` exécute `FileCleaner.spec` et écrit `dist\FileCleaner.exe`. Le spec
empaquette `filecleaner/ui/app.tcss`, les fichiers de données et métadonnées de
Textual, ainsi que les modules de widgets et de pilotes chargés paresseusement
par Textual. L'exécutable n'est pas signé, Windows SmartScreen peut donc avertir
au premier lancement.

Le workflow CI construit le même spec sur `windows-latest` pour chaque tag `v*`
et joint `FileCleaner-windows-x64.zip` — contenant uniquement `FileCleaner.exe` —
à la GitHub Release.

## Développement

```powershell
# Exécuter toute la suite de tests
.\.venv\Scripts\python.exe -m pytest -q

# Vérifier la compilation du package et des outils
.\.venv\Scripts\python.exe -m compileall -q filecleaner tests tools app.py
```

La suite de tests couvre la fidélité du catalogue, la validation des chemins,
l'exécution dry-run et réelle du moteur avec des faux, les analyses de taille,
les instantanés de disque, les formats de rapport (dont HTML), les préférences
et profils, la localisation, la logique de sélection, la planification et la
vérification des désinstallations, le nettoyage des résidus et orphelins,
l'écrasement, ainsi que les écrans Textual headless (`App.run_test`).

La répétition destructive M3/M4 est un outil manuel, hors pytest. Il ne touche
qu'aux objets qu'il crée lui-même : une arborescence temporaire, une clé de
désinstallation `HKCU` unique et une tâche planifiée jetable. Il les supprime
ensuite, y compris en cas d'échec :

```powershell
.\.venv\Scripts\python.exe tools\rehearsal_m3_m4.py --yes
```

Ajoutez `--keep` pour inspecter le bac à sable et les sauvegardes. Sans terminal
élevé, les contrôles de service et de suppression au redémarrage sont signalés
comme ignorés. Lisez la docstring de l'outil avant de l'exécuter.

GitHub Actions (`.github/workflows/ci.yml`) exécute la suite de tests et le
contrôle de compilation byte sur Windows avec Python 3.12 et 3.13 pour les push
sur `main`, les pull requests, les tags de version et le déclenchement manuel.

## Organisation du projet

```
app.py                  Lanceur (délègue à filecleaner.__main__:main)
FileCleaner.spec        Spec PyInstaller de l'exécutable autonome
build.ps1               Wrapper local de build one-file
tools/                  Outils de répétition manuels (hors package)
filecleaner/
  __main__.py           Point d'entrée console (file-cleaner / python -m filecleaner)
  catalog.py            52 options, 8 catégories, 4 préréglages
  selection.py          État de sélection partagé entre l'UI et le moteur
  models.py             Dataclasses plan/rapport/résultat
  disk.py               Inspection de l'espace disque en lecture seule
  safety.py             Validation des chemins et contrôle des racines protégées
  fsops.py              Primitives de suppression (reparse points, nouvel essai read-only)
  shred.py              Écrasement puis suppression au mieux
  services.py           Contrôle des services lors du déverrouillage d'un cache
  restore.py            Fournisseur de points de restauration (PowerShell sur Windows)
  engine/               Moteur d'exécution Python pur (run_plan, estimate_plan)
  report.py             Rendu des rapports TXT/CSV/JSON/HTML
  prefs.py              Préférences JSON et profils de sélection
  i18n.py               Chaînes indonésien/anglais et textes du catalogue
  uninstall.py          Découverte des programmes et plans de désinstallation validés
  uninstaller.py        Exécute les plans et vérifie le registre ensuite
  leftovers.py          Analyse, sauvegarde, écrasement, suppression, planification
  orphans.py            Analyse, sauvegarde, suppression, vérification des orphelins
  system.py             API Windows derrière une interface injectable
  ui/                   Écrans, dialogues, aide, thèmes et TCSS Textual
tests/                  Suite pytest (fixtures et faux uniquement)
images/                 Captures d'écran du README (PNG)
```

## Limitations

- Comportement d'exécution réservé à Windows. L'interface s'importe sur d'autres
  plateformes, mais les opérations de nettoyage propres à Windows y sont
  indisponibles.
- La suppression Appx n'est pas encore disponible ; les packages Appx sont
  listés à titre informatif.
- Les points de restauration système nécessitent que la Protection du système
  soit activée et généralement des droits administrateur. Un échec est affiché
  et demande un acquittement avant de continuer.
- Le nettoyage des services/tâches et certaines cibles système nécessitent un
  terminal élevé. File Cleaner ne demande jamais d'élévation.
- L'écrasement est effectué au mieux. Les SSD, systèmes de fichiers
  copy-on-write, journalisation et caches de contrôleur peuvent conserver
  d'anciens blocs.
- L'exécutable autonome `FileCleaner.exe` n'est pas signé, SmartScreen peut donc
  avertir au premier lancement.

## Contribution

Les issues et pull requests sont les bienvenues. Merci de garder la suite de
tests verte, d'utiliser de faux fournisseurs système dans les tests et de ne
jamais committer de sorties de build ou de fichiers locaux. Exécutez `pytest -q`
et le contrôle de compilation avant d'ouvrir une pull request.

## Licence

[MIT](LICENSE) © 2026 mantly.

File Cleaner est fourni tel quel, sans garantie. Vous êtes responsable de ce que
vous supprimez — vérifiez le dry-run et conservez des sauvegardes.
