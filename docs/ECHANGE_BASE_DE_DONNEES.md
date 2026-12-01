# Échange de données avec une autre base de données

Page **Fichiers Excel > Exporter**, carte « Échange avec une autre base de
données ». Elle crée, pour toute l'année scolaire affichée :

- un classeur Excel `Echange_base_de_donnees_<année>_<date-heure>.xlsx` ;
- au choix, un fichier `.json` au même nom, avec exactement les mêmes lignes.

Les fichiers ne remplacent jamais un fichier existant et sont **relus après
l'enregistrement** : ils ne sont annoncés comme créés que si chaque table y
retrouve le même nombre de lignes. Cet export demande le droit « importer /
exporter » et est inscrit au journal.

## Principe

Chaque table est un tableau **à plat** : une ligne = un fait (un élève, une
note d'un élève dans une matière pour un mois, la moyenne d'un élève pour un
mois ou une période…). Dans le classeur, la première feuille `LISEZ-MOI`
explique le fichier ; chaque autre feuille est une table dont la première
ligne donne les noms des colonnes. Dans le JSON, la clé `tables` contient les
mêmes tables avec leurs colonnes décrites et leurs lignes (objets
`{colonne: valeur}`).

Conventions :

- noms de colonnes en minuscules, sans accent, stables (`version_format`) ;
- notes et moyennes **sur 20, deux décimales**, en nombres ; case vide = pas de
  note ou pas de moyenne (jamais zéro) ;
- cases oui/non : 1 ou 0 ; dates : `AAAA-MM-JJ` ; mois : 1 à 12
  (octobre = 10 … juin = 6) ;
- les identifiants `…_id` sont ceux de la base d'origine ; **l'identifiant d'un
  élève d'un établissement à l'autre est son matricule** ;
- les moyennes, rangs, mentions et décisions sont ceux que GESCO calcule (voir
  `REGLES_DE_CALCUL.md`) ; l'autre base n'a pas à les recalculer.

## Tables (version 1 du format)

| Table | Une ligne = | Colonnes |
|---|---|---|
| `etablissement` | l'établissement (1 ligne) | nom, annee_scolaire, adresse, telephone, email, directeur, devise |
| `classes` | une classe | classe_id, nom, niveau_code, niveau, cycle, option, effectif_inscrits, effectif_total, capacite, professeur_principal |
| `matieres` | une matière d'une classe | matiere_id, classe_id, classe, ordre, nom, coefficient, bareme, facultative |
| `eleves` | un élève inscrit cette année | inscription_id, eleve_id, matricule, nom, prenom, sexe, date_naissance, lieu_naissance, classe_id, classe, statut, nom_pere, nom_mere, contact_parent, adresse, telephone, nom_tuteur, contact_tuteur |
| `notes` | une case saisie (élève, matière, mois) | inscription_id, matricule, classe_id, matiere_id, matiere, mois, libelle_mois, etat, note_sur_20, note_saisie, bareme_saisie |
| `moyennes` | la moyenne générale d'un élève sur une étendue | inscription_id, matricule, classe_id, classe, etendue, type_etendue, libelle_etendue, moyenne, rang, mention, decision, incomplet, statut |
| `moyennes_matieres` | la note d'un élève dans une matière sur une étendue | inscription_id, matricule, classe_id, matiere_id, matiere, etendue, type_etendue, libelle_etendue, note_sur_20, rang_matiere |
| `methodes_calcul` | la méthode de calcul d'un cycle | cycle, methode, description, ponderee, formule |
| `periodes` | une période d'un cycle | cycle, etendue, type_etendue, libelle, mois, mois_composition, poids_composition |

Précisions :

- **Étendue** : `m10`, `m11`… (un mois), la clé d'une période (`t1`, `t2`, `t3`
  pour les compositions et les semestres), ou `annee`. `type_etendue` vaut
  `mois`, `periode`, `sequence` ou `annee`.
- `notes` ne contient que les cases saisies : `etat` vaut `saisie`, `absent` ou
  `dispense`. Une matière sans ligne pour un mois n'a pas été saisie. Un absent
  ou un dispensé n'a pas de `note_sur_20` : la matière est exclue de sa
  moyenne. `note_saisie` et `bareme_saisie` ne sont remplis que si la note a été
  saisie sur un autre barème que 20.
- `moyennes` contient une ligne par élève (partis et abandons compris, sans rang)
  et par étendue du calendrier de sa classe. `rang` tient compte des ex æquo
  (1, 1, 3). `incomplet` = 1 si des notes manquent.
- `matieres.coefficient` est le coefficient **actuel** de la matière. Si ce coefficient
  a changé en cours d'année (voir règles 39 à 45 de `REGLES_DE_CALCUL.md`), l'historique
  n'est **pas** exporté : les `moyennes` exportées restent celles que GESCO a calculées,
  mois par mois, avec le coefficient en vigueur ; ne les recalculez pas avec le seul
  coefficient actuel.
- L'**archivage** (règles 46 à 53 de `REGLES_DE_CALCUL.md`) n'est **pas** exporté :
  toutes les classes sont dans le fichier, archivées comprises, et toutes les matières
  aussi, sans indicateur d'archivage. Pour un mois où une matière était archivée, ses
  `moyennes` exportées sont celles calculées par GESCO sans cette matière.
- `moyennes_matieres` est facultative : décochée, la table existe mais est vide.
- `methodes_calcul.methode` : `compositions` (maternelle, primaire),
  `semestres_compo` (collège, lycée) ou `moyenne_des_mois` (ancienne méthode).

## Export CSV

Même contenu que l'échange, sous forme de fichiers texte à ouvrir dans Excel ou à
envoyer à un autre programme. Écran **Fichiers Excel** → onglet *Exporter* → carte
« Export CSV ».

| Choix | Fichier créé | Contenu |
| --- | --- | --- |
| Élèves | `eleves.csv` | table `eleves` : tous les élèves inscrits de l'année, partis et abandons compris |
| Classes | `classes.csv` | table `classes`, classes archivées comprises |
| Matières et coefficients | `matieres.csv` | table `matieres` (coefficient **actuel**) |
| Notes | `notes.csv` | table `notes` : une ligne par élève, matière et mois |
| Moyennes | `moyennes.csv` | table `moyennes` : mois, périodes et année |
| Classements | `classements.csv` | colonnes de `moyennes`, limitées aux élèves classés, rangées par classe, étendue puis rang |
| Résultats annuels | `resultats_annuels.csv` | colonnes de `moyennes`, lignes de l'étendue `annee`, par classe puis rang (non classés à la fin) |
| Année complète | un dossier : un fichier par table (les 9 tables de l'échange, `moyennes_matieres` comprise) et `LISEZ-MOI.txt` | |

**Un fichier = une table**, avec exactement les colonnes de la table d'échange du
même nom (voir plus haut). L'élève se reconnaît à son **matricule**, identique dans
tous les fichiers.

### Format des fichiers

- Encodage **UTF-8 avec BOM** (marque `EF BB BF` en tête) : Excel affiche les accents
  sans réglage.
- Séparateur **point-virgule** (`;`), fins de ligne CRLF ; la première ligne donne les
  noms des colonnes.
- Un champ qui contient un `;`, un guillemet ou un retour à la ligne est entouré de
  guillemets, le guillemet étant doublé (`"il dit ""oui"""`).
- Les nombres décimaux s'écrivent **avec une virgule et deux décimales** (`15,33`),
  convention d'Excel en français avec ce séparateur ; entiers tels quels ; oui/non =
  `1`/`0` ; dates `AAAA-MM-JJ`.
- Une **case vide** veut dire « pas de valeur » : un élève sans note, absent ou dispensé
  a une case vide, **jamais 0**.
- Un texte qui commencerait par `=`, `@`, une tabulation, ou par `+`/`-` suivi d'autre
  chose que des chiffres, espaces, points et parenthèses est précédé d'une apostrophe,
  pour qu'Excel ne l'exécute pas comme une formule. Les numéros de téléphone
  (`+224 620 00 00 00`) et les nombres négatifs ne sont pas modifiés.
- Un export d'un seul fichier est enregistré sous `Nom_AAAA-AAAA_AAAAMMJJ-HHMMSS.csv`,
  un export de plusieurs fichiers dans un **nouveau dossier** du même style : rien
  n'est jamais écrasé.
- Chaque fichier est **relu après son enregistrement** (octets identiques, mêmes
  colonnes, même nombre de lignes) ; sinon tout ce qui a été écrit est supprimé et un
  message l'explique.
- Une table sans aucune ligne ne donne pas de fichier (« Rien à exporter »), sauf pour
  l'année complète où elle est écrite avec ses seules colonnes.

### Importer un CSV

L'import des élèves (écran **Fichiers Excel** → *Importer des élèves*) accepte un
fichier **.xlsx ou .csv**, reconnu d'après son contenu :

- séparateur `;`, tabulation ou `,` reconnu automatiquement ;
- encodage UTF-8 (avec ou sans BOM), UTF-16 ou **Windows-1252** (CSV enregistré par
  Excel en français) reconnu automatiquement ;
- les matricules restent du texte (`0042` reste `0042`) ; dates `AAAA-MM-JJ` ou
  `JJ/MM/AAAA` ;
- `eleves.csv` exporté par GESCO s'importe tel quel : les colonnes `matricule`, `nom`,
  `prenom`, `sexe`, `date_naissance`, `lieu_naissance`, `classe`, `nom_pere`,
  `nom_mere`, `contact_parent`, `adresse`, `telephone`, `nom_tuteur`, `contact_tuteur`
  sont reconnues ; `inscription_id`, `eleve_id`, `classe_id` et `statut` sont ignorées ;
- **doublons** : le même matricule deux fois dans le fichier est une erreur (la
  seconde ligne n'est pas importée) ; un matricule déjà dans GESCO pour la même
  personne = « déjà présent » (rien n'est créé ni modifié) ; pour une autre personne =
  erreur ; même nom, prénom et date de naissance sous un autre matricule =
  avertissement. Réimporter le même fichier ne crée donc rien.

### Limites

- L'import de CSV ne concerne que les **élèves**. L'import des notes reste réservé aux
  classeurs Excel (sa disposition est différente : une feuille par classe et matière).
- À l'import, le `statut` n'est pas repris : un élève parti ou abandonné dans le
  fichier est inscrit comme élève normal dans l'autre base.
- Les textes neutralisés (apostrophe devant `=`, `@`…) sont relus avec l'apostrophe :
  GESCO ne la retire pas à l'import.
- Un numéro commençant par `+` et contenant des tirets (`+224-620-00-00-00`) n'est pas
  modifié ; Excel peut l'afficher comme un calcul. Écrivez-le avec des espaces.
- Les limites de l'échange (coefficient actuel seul, archivage non exporté) valent
  aussi pour le CSV.

## Ce qui est testé et ce qui ne l'est pas

Testé automatiquement : le contenu de chaque table sur une base de test
(collège + primaire), l'égalité de **chaque moyenne exportée avec celle du moteur
de calcul**, les lignes identiques entre classeur et JSON, la relecture des
fichiers enregistrés, l'écran (cases à cocher, fichiers créés, message sans
élève).

Testé automatiquement pour le CSV (`test/tableur/csv_test.dart`,
`test/import_export/export_csv_test.dart`, `test/ui/carte_csv_test.dart`, un test de
`test/ui/import_eleves_test.dart`) : écriture et lecture du format (BOM, guillemets,
virgule décimale, cases vides, neutralisation des formules, encodages et séparateurs
reconnus), colonnes identiques à celles de l'échange, chaque cellule égale à la table
d'échange, noms de fichiers, dossier et LISEZ-MOI de l'année complète, refus d'écraser,
nettoyage en cas d'échec de la relecture, droits, import de `eleves.csv` dans une
seconde base puis réimport (tout « déjà présent »), détection des doublons, CSV
Windows-1252 et séparé par des virgules, écran.

Non fait : aucun import côté « autre base » n'est fourni par GESCO (le format est
documenté ici pour que l'autre système le lise) ; l'ouverture du classeur
et des fichiers CSV dans Microsoft Excel sous Windows n'a pas été vérifiée à la main.
