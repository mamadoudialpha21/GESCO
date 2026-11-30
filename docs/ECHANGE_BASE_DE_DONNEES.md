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

## Ce qui est testé et ce qui ne l'est pas

Testé automatiquement : le contenu de chaque table sur une base de test
(collège + primaire), l'égalité de **chaque moyenne exportée avec celle du moteur
de calcul**, les lignes identiques entre classeur et JSON, la relecture des
fichiers enregistrés, l'écran (cases à cocher, fichiers créés, message sans
élève).

Non fait : aucun import côté « autre base » n'est fourni par GESCO (le format est
documenté ici pour que l'autre système le lise) ; l'ouverture du classeur dans
Microsoft Excel sous Windows n'a pas été vérifiée à la main.
