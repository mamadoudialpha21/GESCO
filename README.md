# GESCO — gestion des notes scolaires

Application 100 % hors ligne (Flutter + SQLite local). Aucune connexion
Internet, aucun serveur : toutes les données sont dans un fichier sur l'appareil.

Priorité actuelle : version **Windows** complète avec installateur `.exe`. Une
version **Android** (APK) est aussi compilée, mais elle n'a jamais été essayée sur
un téléphone.

## Où en est le projet

Version **0.5.0** (Windows et Android). Les lignes « testé » veulent dire : testé
automatiquement sur GitHub (Flutter 3.50.2) ; **rien n'a encore été essayé à la
main sur un vrai PC ni sur un vrai téléphone** (voir plus bas).

| Domaine | Contenu | État |
|---|---|---|
| Socle | Base SQLite locale, migrations (version 8, testées sur des bases contenant des données), contrôle d'intégrité, copie de précaution avant chaque mise à jour | Testé |
| Cycles et calcul | 4 cycles (maternelle, primaire, collège, lycée avec options SM / SE / SS) ; méthode de calcul par cycle (3 compositions ; mois + compositions + semestres) ; moyennes, rangs avec ex æquo, mentions, décisions, statistiques ; règles dans `docs/REGLES_DE_CALCUL.md` | Testé ; **règles non comparées aux textes officiels** |
| Programmes | Matières et coefficients par cycle (et par option au lycée), ajoutés automatiquement à toutes les classes concernées ; ajout de classe depuis l'écran | Testé |
| Coefficients et archivage | Un coefficient modifié s'applique à partir d'un mois choisi (les mois déjà notés gardent le leur, les bulletins le signalent) ; une matière ou une classe s'archive à partir d'un mois sans effacer ses notes (`docs/REGLES_DE_CALCUL.md`) | Testé |
| Formule du semestre | Trois formules (A, B, C) au choix **par année scolaire**, A par défaut ; la formule C peut dépasser 20 et n'applique alors ni seuil ni mention | Testé ; **règle à valider avec la pratique de l'établissement** |
| Accès | Premier démarrage : « Créer un administrateur » (code de récupération affiché une fois) ou « Utiliser sans compte » ; comptes et rôles activables plus tard sans perdre de données (`docs/ACCES_ET_COMPTES.md`) | Testé |
| Paramètres | Établissement et logo, années, classes, matières, enseignants, notation, périodes, formules de calcul, résultats, cycles et programmes | Testé |
| Inscriptions | Fiches élèves, réinscription, photo, recherche, import d'élèves depuis Excel | Testé ; **fiche élève complète imprimable : à faire** |
| Notes | Saisie par classe et par mois, évaluations, absent / dispensé, case vide ≠ 0, import des notes depuis Excel | Testé |
| Résultats et impressions | Classement par mois, période et année ; bulletins PDF (8 styles, dont le « Modèle Guinée » mensuel, composition, semestre et annuel avec ministère, IRE, DCE, drapeau, signature et cachet) d'un élève ou de toute la classe ; résultats annuels ; appréciations automatiques ; fiche de notes et liste de classe imprimables | Testé (génération des PDF) ; **impression sur papier non vérifiée** |
| Excel et CSV | 10 exports Excel, 7 exports CSV (élèves, classes, matières, notes, moyennes, classements, résultats annuels) et l'année complète en CSV, relus après écriture ; listes de notes vierges pour les enseignants ; échange avec une autre base de données (Excel + JSON, `docs/ECHANGE_BASE_DE_DONNEES.md`) | Testé ; **ouverture dans Microsoft Excel non vérifiée** |
| Sécurité | Connexion, rôles et permissions, journaux, sauvegarde et restauration | Testé ; **sauvegarde/restauration non essayées sur un vrai Windows** |
| Android et impression | Interface adaptative (téléphone, tablette, PC), saisie des notes au doigt (clavier numérique, boutons Absent / Dispensé / Effacer), aperçu et impression directe des PDF (Windows et Android), partage des fichiers sur Android, couche `lib/platform/` pour les dossiers et l'ouverture des fichiers | APK compilé par GitHub, interface et service d'impression testés automatiquement ; **rien essayé sur un vrai téléphone ni sur une vraie imprimante** |
| Gestion des enseignants | Emplois du temps, listes d'élèves par classe et matière, suivi de la saisie par enseignant | À faire |
| Formules de calcul de l'administrateur | Par cycle et par année scolaire, l'administrateur choisit le modèle GESCO ou écrit une formule par période et pour l'année (`moy`, `somme`, `min`, `max`, `arrondi`, mois, périodes) ; vérification en français avant activation, test sur des notes fictives, retour au modèle, verrou d'une année archivée, journal ; le logiciel applique ces formules partout (résultats, rangs, bulletins, exports). Règles 64 à 84 de `docs/REGLES_DE_CALCUL.md` | Testé ; **pas de formule par classe ni par matière, pas de modèles enregistrés par l'utilisateur ; jamais essayé à la main** |
| Serveur local (Wi-Fi) et application Android « GESCO PROF » | Voir le cahier des charges | À faire |

## Ce que « vérifié » veut dire ici

**Résultat réel du dernier passage complet sur GitHub** (Flutter 3.50.2, figé dans
le workflow) :

| Contrôle | Résultat |
|---|---|
| Analyse statique du code (bloquante pour les erreurs et avertissements) | 0 erreur, 0 avertissement ; 118 remarques d'information qui ne bloquent pas (109 avis de dépréciation de `package:flutter/material.dart`, 9 guillemets de style) |
| Tests automatiques (moteur de calcul, base de données, migrations, dépôts, interface téléphone / tablette / PC, PDF, Excel, CSV) | **2 196 réussis, 0 échec** |
| Parcours complet sur base vide (`test/app/parcours_complet_test.dart`) | Réussi : établissement, année, classe, matières, élèves, fiche de notes, saisie (absent, dispensé, case vide), classement, bulletins, exports Excel et CSV relus, sauvegarde, réouverture, restauration, nouvelle année ; résultats attendus calculés à la main |
| Compilation Android (`flutter build apk --release`) | Réussie (APK de 77 Mo), aucune permission Internet |
| Compilation Windows (`flutter build windows --release`) | Réussie |
| Démarrage de `gesco.exe` sur Windows | L'application s'ouvre, la base est créée au bon endroit et le contrôle d'intégrité est correct |
| Installateur `GESCO-Setup-0.5.0.exe` (Inno Setup) | Produit par le même passage |
| Captures d'écran des écrans (branche `captures`) | Produites par un test |

**Ce qui n'est pas vérifié** : l'installation elle-même, l'aspect et le
comportement de l'interface au clavier et à la souris, l'impression sur papier,
l'ouverture des fichiers dans Microsoft Excel et dans un tableur de téléphone, la
sauvegarde et la restauration sur un vrai PC, et tout ce qui touche à Android
(installation de l'APK, démarrage, clavier tactile, partage, impression). Le parcours
complet ci-dessus s'exécute sur le moteur, la base et les générateurs de
documents, pas en cliquant dans chaque écran. Rien de tout cela n'est considéré
comme fonctionnel tant que la liste de `docs/VERIFICATION_MANUELLE.md` n'a pas été
parcourue sur un vrai PC (et la section L sur un vrai téléphone).

## Vérifier et compiler

### Option A — GitHub (recommandé, rien à installer)

1. Créez un dépôt GitHub (privé si vous voulez) et envoyez-y tout le contenu de
   ce dossier, y compris le dossier caché `.github`.
2. Ouvrez l'onglet **Actions** : le workflow « GESCO - tests et installateur
   Windows » se lance seul (ou bouton *Run workflow*).
3. Le premier job (`Analyse et tests`) lance l'analyse statique puis les tests.
   Une erreur ou un avertissement de l'analyse, ou un test en échec, arrête
   tout ; les simples remarques d'information (dépréciations, style) n'arrêtent
   rien. Les deux jobs suivants ne démarrent que si le premier est vert :
   `Compilation et installateur .exe` produit `GESCO-Setup-0.5.0.exe` et
   `Compilation de l'APK Android` produit `app-release.apk`. Les deux sont
   téléchargeables en bas de la page de l'exécution (*Artifacts*). La version de
   Flutter est figée dans `.github/workflows/build-windows.yml`
   (`FLUTTER_VERSION`).
4. Si une étape devient rouge, copiez-moi son message d'erreur : je corrige.

### Option B — sur votre PC Windows

1. Installez Flutter (https://docs.flutter.dev/get-started/install/windows),
   **Visual Studio Build Tools** avec la charge de travail « Développement
   Desktop en C++ », et **Inno Setup 6** (https://jrsoftware.org/isdl.php).
2. Dans PowerShell, à la racine du projet :

   ```powershell
   Set-ExecutionPolicy -Scope Process Bypass
   .\scripts\build_windows.ps1
   ```

   Le script lance les tests du moteur de calcul, compile et crée
   l'installateur dans `installer\Output`.
3. Les tests de la base de données ont besoin de `sqlite3.dll` sous Windows : ils
   sont exécutés automatiquement par GitHub (option A). Pour les lancer sur
   votre PC, placez `sqlite3.dll` à la racine du projet puis
   `.\scripts\build_windows.ps1 -ToutesLesTests`.

### Premier essai de l'application

Après compilation, lancez `gesco.exe` et suivez `docs/VERIFICATION_MANUELLE.md`.

### Android

Le workflow compile aussi l'application Android (job « Compilation de l'APK
Android », `flutter build apk --release`). Le fichier `app-release.apk` est
téléchargeable en bas de la page de l'exécution (*Artifacts*, élément
**GESCO-apk-android**).

- L'APK est **signé avec la clé de débogage** de Flutter : il s'installe à la
  main (autoriser l'installation d'applications inconnues) mais ne peut pas être
  publié tel quel sur le Play Store.
- GESCO ne demande **pas** la permission Internet ; le workflow fait échouer la
  compilation si elle apparaissait. Il demande seulement la lecture des
  fichiers et photos (choix d'un logo, d'une photo, d'un fichier Excel).
- Les fichiers créés (bulletins, exports, sauvegardes) sont dans le dossier de
  l'application, `Android/data/gn.gesco.gesco/files/GESCO`. On les envoie ailleurs
  avec le bouton **Partager**. Le choix d'un dossier externe ou d'une clé USB pour
  les sauvegardes n'est proposé que sur ordinateur.
- **Désinstaller GESCO efface ses données** : partagez une sauvegarde hors du
  téléphone avant.
- L'application n'a jamais été lancée sur un vrai téléphone : le démarrage, la
  base de données et l'impression sur Android sont à vérifier avec la section L
  de `docs/VERIFICATION_MANUELLE.md`.

## Où sont les données ?

Sous Windows : `%APPDATA%\gn.gesco\gesco\gesco.db`. Ce dossier est conservé
lors des mises à jour et de la désinstallation. Le chemin exact est rappelé sur
le Tableau de bord. La sauvegarde et la restauration sont intégrées (menu
Sécurité > Sauvegardes) ; copier ce fichier (application fermée) reste une
sauvegarde complète. Avant toute mise à jour de la base, une copie est faite
dans le dossier `sauvegardes`.

## Structure

```
lib/domain/         Moteur de calcul (Dart pur) : arrondi, cycles et niveaux,
                    calendriers et méthodes par cycle, moteur de résultats,
                    statistiques, permissions
lib/data/           Schéma SQLite, migrations, dépôts (établissement, années,
                    classes, matières, programmes, élèves, notes, évaluations...)
lib/app/            État partagé, services, calcul d'une classe, bulletins
lib/documents/      PDF : bulletins (8 styles), classements, listes, fiches de notes
lib/import_export/  Exports Excel, échange avec une autre base, imports
lib/tableur/        Lecture et écriture des classeurs .xlsx
lib/sauvegarde/     Sauvegarde et restauration de la base
lib/platform/       Système hôte : dossiers, ouverture et partage de fichiers,
                    impression (Windows, Android)
lib/ui/             Écrans : tableau de bord, inscriptions, notes, évaluations,
                    résultats, Excel, paramètres, sécurité
test/               Tests du moteur, de la base, des migrations, de l'interface,
                    des PDF et des fichiers Excel
tool/               Captures d'écran automatiques (relecture de l'interface)
docs/               Règles de calcul, règles des inscriptions et des notes,
                    accès et comptes, format de sauvegarde, échange avec une
                    autre base, cahier des charges, liste de vérification
                    manuelle
installer/          Script Inno Setup de l'installateur Windows
scripts/            Script de construction pour votre PC
.github/            Workflow de vérification et de compilation automatiques
```

Les dossiers `windows/`, `android/`... sont générés par `flutter create` (le
workflow et le script le font automatiquement) ; il n'est pas nécessaire de les
envoyer sur GitHub.

## Choix techniques

- **SQL direct (sqflite_common_ffi)** plutôt que Drift : Drift demande une
  génération de code impossible à contrôler dans l'environnement de rédaction.
  Les données restent dans un fichier SQLite local.
- **État de l'application par `ChangeNotifier`** (inclus dans Flutter) plutôt
  que Riverpod : une dépendance de moins à résoudre.
- **Pas de mode WAL** : le journal SQLite par défaut garde un seul fichier, ce
  qui simplifie la sauvegarde sur clé USB.
- Interface adaptative d'après la largeur de la fenêtre : moins de 600 px
  (téléphone) barre de navigation en bas avec un bouton « Plus » ; de 600 à
  1023 px (tablette) menu réduit sur le côté ; à partir de 1024 px (ordinateur)
  menu complet. Sur mobile, la grille de notes s'utilise au doigt (clavier
  numérique, boutons sous le tableau) et ses en-têtes se replient quand le
  clavier est ouvert.
- Tout ce qui dépend du système (dossiers, ouverture et partage de fichiers,
  impression) passe par `lib/platform/` : Windows ouvre avec `start`, Android
  avec l'application choisie par le système ou la feuille de partage.
- Impression : aperçu des pages puis boîte d'impression du système (paquet
  `printing`) ; l'export PDF reste disponible.
