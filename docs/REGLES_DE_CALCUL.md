# Règles de calcul de GESCO

Ces règles pilotent **tous** les résultats (moyennes, rangs, mentions,
bulletins). Elles sont implémentées dans `lib/domain/` et vérifiées par les
tests de `test/domain/`. **Relisez-les : si une règle ne correspond pas à la
pratique de votre établissement, dites-le avant que l'interface ne soit bâtie
dessus.**

Les règles marquées ⚠ sont des choix par défaut proposés, à valider.

## Représentation des nombres

1. Notes, coefficients et moyennes sont stockés en **centièmes entiers**
   (14,75 → 1475 ; coefficient 2,5 → 250). Aucun nombre à virgule flottante :
   pas d'erreur d'arrondi cachée.
2. Une note est comprise entre 0,00 et 20,00. Un coefficient est > 0.
3. Les notes brutes ne sont jamais modifiées par un changement de
   coefficient : les moyennes sont recalculées à chaque fois.

## Cellules de notes (élève × matière × mois)

4. Quatre états : **note saisie**, **absent**, **dispensé**, **non saisie**.
5. Seule une note saisie compte dans les calculs. Absent, dispensé et non
   saisie sont **exclus** (au numérateur *et* au total des coefficients) :
   une note manquante n'est **jamais** un zéro. ⚠
6. Un vrai zéro saisi (0,00) est compté normalement.
7. Un mois est dit **incomplet** s'il manque une matière (non saisie ou
   absent). « Dispensé » n'est pas un manque.

## Moyennes

8. **Moyenne d'un mois** = Σ(note × coefficient) ÷ Σ(coefficients), sur les
   matières ayant une note saisie.
9. **Moyenne d'un trimestre** = moyenne des moyennes mensuelles disponibles
   (T1 = octobre, novembre, décembre ; T2 = janvier, février, mars ;
   T3 = avril, mai, juin).
10. **Moyenne annuelle** = moyenne des moyennes trimestrielles disponibles.
11. **Arrondi** : chaque moyenne affichée est arrondie à 2 décimales, demi vers
    le haut (10,005 → 10,01). Les moyennes de niveau supérieur sont calculées
    **à partir des moyennes affichées** du niveau inférieur, pour que vous
    puissiez refaire le calcul à la main sur les documents. ⚠
    Exemple : 12,89 ; 13,89 ; 13,56 → T1 = 13,45 (sans arrondi intermédiaire,
    on obtiendrait 13,44).
12. Si un mois ou un trimestre n'a aucune note, il est ignoré dans la moyenne
    supérieure et le résultat est marqué **incomplet** (jamais traité comme 0). ⚠
13. Note d'une matière au trimestre (bulletin) = moyenne de ses notes
    mensuelles saisies. Quand toutes les notes sont saisies, la moyenne
    générale du bulletin est exactement Σ(note × coef) ÷ Σ(coef). Si
    des matières manquent sur des mois différents, le bulletin est marqué
    incomplet car les deux façons de calculer peuvent différer de quelques
    centièmes. ⚠

## Rangs

14. Classement par moyenne décroissante (sur la moyenne arrondie).
15. **Ex æquo** : même rang, le suivant saute (1, 1, 3, 4).
16. Un élève sans moyenne n'a pas de rang. Un élève dont le résultat est
    incomplet est classé, avec l'indicateur « incomplet ». ⚠

## Mentions, décisions, admission (valeurs par défaut modifiables)

17. Admis si moyenne ≥ **10,00** (seuil d'admission).
18. Mentions : Passable ≥ 10 ; Assez bien ≥ 12 ; Bien ≥ 14 ; Très bien ≥ 16 ;
    Excellent ≥ 18 ; en dessous de 10 : aucune mention. ⚠
19. Décision d'un mois ou trimestre : « Admis(e) » ≥ 10, sinon
    « Non admis(e) ». Décision annuelle : « Admis(e) en classe supérieure »
    ≥ 10, sinon « Redouble ». ⚠
20. Couleurs : rouge < 10 ; orange de 10 à 11,99 ; vert ≥ 12 (seuil « bon »
    modifiable).
21. Tous ces seuils et libellés sont enregistrés **par année scolaire** dans
    la base (table `config_resultats`) : les modifier ne change pas les
    résultats des années passées.

## Statistiques de classe

22. Effectif = tous les inscrits. Filles / garçons = selon le sexe enregistré.
23. « Évalués » = élèves ayant une moyenne pour la période. Admis, non admis,
    moyenne de la classe, meilleure et plus faible moyenne, taux de réussite
    et répartition par mention sont calculés sur les **évalués**.
24. Taux de réussite = admis ÷ évalués, en pourcentage à 2 décimales.

## Méthodes de calcul par cycle (modèle GESCO)

Depuis la version 5 de la base, la méthode de calcul dépend du **cycle** de la
classe : maternelle, primaire, collège, lycée (le lycée a trois options : SM,
SE, SS, qui ont chacune leurs matières mais la même méthode). Chaque cycle a son
calendrier, réglable dans Paramètres > Périodes. Les règles 1 à 24 ci-dessus
restent valables (centièmes, arrondi, absents exclus, rangs, mentions).

⚠ **Ces méthodes décrivent la demande de l'établissement. Elles n'ont pas été
comparées aux textes officiels du ministère : c'est pourquoi elles sont
appelées « modèle GESCO ».** Si votre inspection applique une autre règle, la
méthode « Ancienne méthode » (moyenne des mois) reste disponible par cycle.

### Maternelle et primaire : trois compositions

25. Trois compositions par an : **décembre = composition 1, mars = composition 2,
    juin = composition 3**. Seules ces trois saisies de notes existent.
26. Moyenne d'une composition = somme des notes de la composition ÷ nombre de
    matières (règle 8 : Σ(note × coef) ÷ Σ(coef), identique quand tous les
    coefficients valent 1).
27. **Note finale = somme des moyennes des compositions ÷ nombre de
    compositions** (moyennes arrondies à 2 décimales, règle 11). Une composition
    sans note est ignorée et le résultat est marqué incomplet.
28. Le classement se fait par composition et pour l'année (note finale).

### Collège et lycée : notes mensuelles et semestres

29. Chaque élève doit avoir une note dans chaque matière **pour chaque mois, d'octobre
    à juin**. Moyenne d'un mois = somme des notes ÷ nombre de matières
    (règle 8 si les coefficients diffèrent).
30. **Janvier = composition 1, juin = composition 2** : leur moyenne mensuelle est
    la moyenne de la composition.
31. **Semestre 1** = (2 × composition 1 + moyenne des mois d'octobre, novembre et
    décembre) ÷ 3. **Semestre 2** = (2 × composition 2 + moyenne des mois de
    février, mars, avril et mai) ÷ 3.
32. **Année = (semestre 1 + semestre 2) ÷ 2.**
33. Classements possibles : par mois, par semestre, pour l'année ; bulletins par
    semestre et annuel, pour un élève ou toute la classe.

### Interprétation à valider ⚠

34. La demande décrit le semestre comme « composition × 2 + la **somme** des
    moyennes des mois, le tout divisé par 3 ». Pris à la lettre, ce calcul
    dépasserait 20 (trois mois de 15 donneraient (30 + 45) ÷ 3 = 25). GESCO
    applique donc : **(2 × composition + moyenne des autres mois) ÷ 3**, où « moyenne
    des autres mois » est la moyenne de leurs moyennes mensuelles, arrondie à 2
    décimales avant d'être combinée. Le semestre reste ainsi sur 20, et la
    composition compte deux fois plus qu'un ensemble de mois. Exemple : composition
    18 ; octobre 14, novembre 15,33, décembre 16 → moyenne des mois 15,11 →
    semestre 1 = (36 + 15,11) ÷ 3 = 17,04.
35. Un mois sans aucune note est ignoré dans la moyenne des autres mois. Si la
    composition manque, le semestre est la moyenne des autres mois seule ; si
    tous les autres mois manquent, c'est la composition seule. Dans les deux cas
    le résultat est marqué **incomplet**. L'option « Exiger tous les mois pour calculer
    une période » (Paramètres > Résultats) supprime la moyenne tant qu'il manque une partie.
36. **Pondération** : par défaut les moyennes sont pondérées par les coefficients
    (identique à « somme des notes ÷ nombre de matières » quand tous valent 1).
    L'option « moyenne simple » ignore les coefficients (Paramètres > Périodes,
    par cycle).

### Compatibilité

37. Les années déjà créées gardent leur calendrier : la mise à jour de la base
    (version 5) ne remplace que les calendriers standard non modifiés des années
    non archivées. Une année archivée ou un calendrier personnalisé reste sur
    l'ancienne méthode. Avant toute mise à jour, une copie de la base est
    enregistrée dans le dossier `sauvegardes`.
38. Les matières et coefficients se règlent **par cycle** (et par option au lycée)
    dans Paramètres > Cycles et programmes : une matière ajoutée au programme est
    ajoutée à toutes les classes concernées. Une matière qui a déjà des notes ou des
    évaluations n'est jamais retirée d'une classe automatiquement.

### Coefficient modifié en cours d'année (base version 7)

39. Le coefficient d'une matière, et son caractère facultatif, peuvent changer
    **à partir d'un mois choisi** (Paramètres > Classes et matières, ou
    Paramètres > Cycles et programmes). Chaque mois est calculé avec le
    coefficient que la matière avait **ce mois-là** : moyenne du mois =
    Σ(note × coefficient du mois) ÷ Σ(coefficients du mois) (règle 8). Une matière
    devenue facultative à partir d'un mois sort de la moyenne à partir de ce mois.
40. **Un mois déjà noté ne change jamais.** Si la matière a une note ou une
    évaluation un mois donné, ou si la classe a verrouillé ce mois, ce mois garde
    l'ancien coefficient : GESCO refuse un début de changement qui le toucherait
    (message en français, avec le premier mois possible). Sans mois choisi, le
    changement commence « dès que possible » : au mois qui suit le dernier mois
    noté ou verrouillé, ou dès octobre si rien n'est noté. Si tous les mois sont
    notés ou verrouillés, le coefficient ne peut plus changer dans cette classe.
    Dans le programme d'un cycle, la même règle s'applique **classe par classe** ;
    le résultat indique les classes où le changement a commencé plus tard que
    demandé.
41. Les moyennes de composition, de semestre et d'année sont calculées à partir des
    moyennes mensuelles (règles 9, 10, 27, 31, 32), **chacune avec le coefficient de son
    mois**. Le coefficient n'intervient pas dans la note d'une matière (règle 13).
42. Bulletins et écrans : un **astérisque (*)** suit le coefficient d'une matière dont
    le coefficient a changé pendant la période. Le coefficient affiché est celui du
    dernier mois qui a des notes dans la période. Dans le « Modèle Guinée », la case
    « points » de la ligne TOTAUX est alors laissée vide (Σ(note × coef) n'a pas de
    sens avec des coefficients différents) et une note de bas de tableau l'explique.
43. Exemple (calculé à la main). Maths : coefficient 2 jusqu'en novembre, 4 à partir de
    décembre ; Français : coefficient 2. Notes Maths 14 / 10 / 12 et Français 16 / 12 / 14
    en octobre / novembre / décembre.
    - Octobre : (14 × 2 + 16 × 2) ÷ (2 + 2) = 60 ÷ 4 = **15,00**
    - Novembre : (10 × 2 + 12 × 2) ÷ 4 = 44 ÷ 4 = **11,00**
    - Décembre : (12 × 4 + 14 × 2) ÷ (4 + 2) = 76 ÷ 6 = 12,666… → **12,67**

    Si le coefficient 4 s'appliquait aussi à octobre, octobre vaudrait
    (14 × 4 + 16 × 2) ÷ 6 = 88 ÷ 6 = 14,67 : le bulletin d'octobre déjà remis aurait
    changé. C'est ce que la règle 40 empêche. Ces trois valeurs sont vérifiées par
    `test/app/bulletins_coefficient_historique_test.dart` ; le cas de deux élèves
    dont le classement s'inverse est dans `test/domain/historique_coefficients_test.dart`.
44. **Mise à jour de la base** : la version 7 ajoute la table
    `matiere_coefficient_historique` ; aucune donnée existante n'est modifiée. Une
    matière sans historique garde son coefficient toute l'année, comme avant.
45. ⚠ **Limite** : le format d'échange (version 1, `ECHANGE_BASE_DE_DONNEES.md`) ne
    contient que le coefficient **actuel** d'une matière, pas son historique. Les
    moyennes et rangs exportés sont ceux calculés par GESCO avec l'historique ; une
    autre base qui les recalculerait avec le seul coefficient actuel obtiendrait des
    valeurs différentes pour les mois passés.

### Archivage des classes et des matières (base version 8)

46. **Matière archivée à partir d'un mois** (Paramètres > Classes et matières, bouton
    « Archiver » de la matière) : comme un changement de coefficient, l'archivage
    commence à un mois choisi. À partir de ce mois, la matière n'est plus attendue :
    plus de saisie dans la grille des notes, elle sort de la moyenne (comme une
    matière facultative) et ne rend plus le mois **incomplet** (règle 7). Les mois
    d'avant gardent la matière **avec ses notes** : leurs moyennes, leurs rangs et
    leurs bulletins ne changent jamais. Aucune note n'est supprimée.
47. **Un mois déjà noté ne s'archive pas.** Même protection que pour le coefficient
    (règle 40) : si la matière a une note ou une évaluation un mois donné, ou si la
    classe a verrouillé ce mois, ce mois garde la matière ; GESCO refuse un début qui
    le toucherait (message en français, avec le premier mois possible). Sans mois
    choisi, l'archivage commence « dès que possible ». Si tous les mois sont notés ou
    verrouillés, la matière ne peut plus être archivée dans cette classe.
48. **Restauration** : le bouton « Restaurer » remet la matière dans la moyenne à
    partir d'un mois (le premier mois libre par défaut). Les mois archivés avant ce
    mois le restent. L'archivage est indépendant du coefficient : archiver puis
    restaurer ne modifie pas le coefficient, et un changement de coefficient garde
    l'état d'archivage de chaque mois.
49. **Bulletins** : la ligne d'une matière figure sur un bulletin tant que la matière
    n'est pas archivée sur **toute** la période du bulletin. Une matière archivée en
    décembre figure donc sur les bulletins d'octobre et de novembre, sur ceux du
    semestre qui contient ces mois, mais plus sur celui de décembre. Archiver une
    matière n'est pas un changement de coefficient : aucun astérisque (règle 42).
50. Exemple (calculé à la main). Maths, Français, Anglais : coefficient 2 chacune.
    Notes Maths 14 / 10 / 12, Français 16 / 12 / 14, Anglais 12 / 8 en octobre /
    novembre / décembre. L'anglais est archivé à partir de décembre.
    - Octobre : (14 × 2 + 16 × 2 + 12 × 2) ÷ 6 = 84 ÷ 6 = **14,00**
    - Novembre : (10 × 2 + 12 × 2 + 8 × 2) ÷ 6 = 60 ÷ 6 = **10,00**
    - Décembre (anglais plus attendu) : (12 × 2 + 14 × 2) ÷ 4 = 52 ÷ 4 = **13,00**

    Les trois valeurs sont vérifiées par `test/app/bulletins_archivage_test.dart` ; le
    cas de deux élèves dont le classement change avec l'archivage (octobre :
    12,89 et 13,33 ; décembre : 13,71 et 12,57) est dans
    `test/domain/historique_coefficients_test.dart` et
    `test/data/archivage_depot_test.dart`.
51. **Classe archivée** (menu « Actions » de la classe) : elle disparaît des listes de
    travail de l'**année en cours** (inscriptions, saisie des notes, résultats,
    bulletins, exports Excel, tableau de bord) ; ses élèves, ses matières, ses notes
    et ses résultats sont conservés. Elle reste visible dans les **anciennes années**
    (années non actives), et dans Paramètres > Classes et matières avec le filtre
    « Classes archivées ». Une classe d'une année archivée ne peut pas être
    archivée ni restaurée (l'année ne se modifie plus). La restauration la remet
    dans les listes ; rien n'est recalculé.
52. **Mise à jour de la base** : la version 8 ajoute une colonne `archivee` (0 par
    défaut) aux tables `classe`, `matiere_classe` et `matiere_coefficient_historique`.
    Toutes les lignes existantes valent 0 : rien n'est caché, aucune donnée n'est
    modifiée. Une copie de précaution de la base est faite avant la mise à jour.
53. ⚠ **Limites** : le format d'échange (version 1) n'indique pas qu'une matière ou
    une classe est archivée ; le fichier d'échange contient toutes les classes, y
    compris archivées, mais sans l'indicateur d'archivage. Une matière
    « archivée à partir d'un mois futur » est cachée de la liste par défaut des
    matières (son état courant est celui de juin) alors qu'elle reste attendue
    jusque-là : le filtre « Matières archivées » la montre, avec son mois d'archivage.
