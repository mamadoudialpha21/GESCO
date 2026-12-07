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
31. **Semestre 1** = octobre, novembre, décembre + composition 1 (janvier).
    **Semestre 2** = février, mars, avril, mai + composition 2 (juin). La composition
    compte double. La formule exacte se choisit **par année scolaire** (règles 54 à
    63) ; par défaut, la formule A : (2 × composition + moyenne des autres mois) ÷ 3.
32. **Année = (semestre 1 + semestre 2) ÷ 2.**
33. Classements possibles : par mois, par semestre, pour l'année ; bulletins par
    semestre et annuel, pour un élève ou toute la classe.

### Formule du semestre : le choix de l'établissement

34. La demande décrit le semestre comme « composition × 2 + la somme des moyennes des
    mois, le tout divisé par 3 ». Pris à la lettre, ce calcul dépasse 20. Trois
    formules sont donc proposées, au choix pour chaque année scolaire (règles 54 à
    63). **L'établissement a choisi la formule A comme valeur par défaut.**
    Exemple de contrôle, utilisé dans les tests : composition 18 ; octobre 14,
    novembre 15,33, décembre 16 → somme des autres mois 45,33, moyenne 15,11 →
    **A = 17,04 ; B = 16,27 ; C = 27,11**.
35. Notes manquantes : jamais comptées pour zéro. Voir la règle 57 (formules A et B)
    et la règle 58 (formule C). L'option « Exiger tous les mois pour calculer une
    période » (Paramètres > Résultats) supprime la moyenne tant qu'il manque une
    partie, avec n'importe quelle formule.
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

### Formule du semestre : réglage par année scolaire

54. **Réglage** : Paramètres > Résultats > « Formule de la moyenne de semestre
    (collège et lycée) », propre à chaque année scolaire. Trois options, avec
    p = poids de la composition (2 par défaut) :
    * **A** : (p × composition + moyenne des autres mois) ÷ (p + 1), la moyenne des
      autres mois étant arrondie à 2 décimales avant d'être combinée. Reste sur 20.
      C'est la formule appliquée par GESCO jusqu'ici.
    * **B** : (p × composition + somme des autres mois) ÷ (p + nombre d'autres mois),
      soit ÷ 5 au semestre 1 (3 autres mois) et ÷ 6 au semestre 2 (4 autres mois).
      Reste sur 20.
    * **C** : (p × composition + somme des autres mois) ÷ (p + 1), soit ÷ 3 : la
      formule littérale de la demande. Peut dépasser 20 : jusqu'à 33,33 au semestre 1
      et 40,00 au semestre 2 (règle 59).
    Dans les trois cas, l'année = (semestre 1 + semestre 2) ÷ 2, calculée à partir des
    moyennes de semestre arrondies (règle 11), et la moyenne d'un mois ne change pas.
    La formule s'applique aussi à la note de chaque matière.
55. **Valeur par défaut** : la formule A. Les années déjà créées restent en A (leur
    configuration ne contient pas ce réglage ; aucune migration, aucune donnée
    modifiée). Une **nouvelle année** repart de A, même quand elle copie les classes
    et les seuils de l'année précédente : la formule n'est pas recopiée.
56. **Changement et année archivée** : changer la formule demande une confirmation
    qui rappelle que les moyennes de semestre et d'année, les bulletins, les rangs et
    les statistiques de l'année sont recalculés (aucune note n'est modifiée ; le
    retour à l'ancienne formule est possible). Le changement est inscrit au journal
    (« formule du semestre : A → B »). **Une année archivée n'est jamais modifiée** :
    l'enregistrement de ses seuils, de ses règles de calcul et de sa formule est
    refusé par la base de données, et l'écran est en lecture seule. Pour changer, il
    faut d'abord rouvrir l'année (Paramètres > Années scolaires).
57. **Formules A et B, parties manquantes** : une composition ou un mois sans note
    (non saisi, absent) n'est jamais un zéro. Formule A : moyenne des mois présents ;
    composition absente → moyenne des autres mois ; autres mois absents →
    composition seule. Formule B : les parties présentes sont pondérées (poids p pour
    la composition, 1 pour chaque mois présent), donc le diviseur est p + nombre de
    mois présents (exemple : octobre 13, décembre 14, composition 17 → (34 + 27) ÷ 4 =
    15,25, et non ÷ 5) ; composition absente → moyenne des mois présents ;
    mois absents → composition seule. Dans tous ces cas le résultat est marqué
    **incomplet**.
58. **Formule C, parties manquantes** : le diviseur est fixe ; une partie absente
    reviendrait à la compter pour zéro. Il n'y a donc de moyenne de semestre que si
    la composition **et** tous les autres mois ont une moyenne ; sinon la moyenne est
    vide (« — »), le semestre est incomplet, et l'année se calcule sur les semestres
    disponibles comme pour les autres formules.
59. **Formule C : moyennes au-delà de 20.** Pour les semestres et l'année d'une classe
    de collège ou de lycée, GESCO **ne tronque rien** et n'applique **ni mention, ni
    décision, ni seuil d'admission de 10/20, ni code couleur, ni nombre d'admis, ni
    taux de réussite, ni appréciation automatique** : ces seuils sont définis pour des
    moyennes sur 20, et les appliquer en silence donnerait des résultats faux (tout
    élève « admis » ou « excellent » par construction). Le **rang** est conservé : il
    ne dépend que de l'ordre des moyennes. Les mois, les compositions du primaire et de
    la maternelle et les calendriers sans composition ne sont pas concernés. Un
    **avertissement visible** est affiché : page Résultats (élèves et classes), grille
    de notes, tableau de bord, appréciations, bulletin (la moyenne s'imprime sans
    « / 20 », avec une note : « la moyenne peut dépasser 20 ; aucune mention ni décision
    n'est calculée »). La décision et l'appréciation du conseil de classe peuvent
    toujours être saisies à la main.
60. **Établissement et exports avec la formule C** : une classe dont la moyenne annuelle
    peut dépasser 20 est exclue de la moyenne générale, du taux de réussite, du nombre
    d'admis et du palmarès de l'établissement (mélanger des moyennes sur 20 et
    au-delà n'a pas de sens) ; le tableau de bord la liste. Exports Excel : les
    colonnes admis / non admis / taux de la classe valent « — », la classe n'entre pas
    dans les agrégats, et les listes d'admis et de non admis ne la contiennent pas (l'en-tête
    la nomme). L'échange avec une autre base écrit la formule de l'année dans la
    description de la méthode de calcul.
61. **Tests (résultats attendus calculés à la main)** :
    `test/domain/formule_semestre_test.dart` (les trois formules, exemple de
    contrôle 17,04 / 16,27 / 27,11, deux semestres et année, valeurs maximales, notes
    manquantes, échelle, rangs, statistiques), `test/app/formule_semestre_calcul_test.dart`
    (base de données → moyennes, statistiques, classement, établissement,
    appréciations, bulletins), `test/data/formule_semestre_depot_test.dart` (défaut A,
    anciennes années, nouvelle année, verrou d'année archivée, journal),
    `test/ui/formule_semestre_ui_test.dart` (écran de réglage, page Résultats).
62. ⚠ **Limites** : le texte exact imprimé dans le PDF du bulletin n'est pas relu par un
    test (seuls la moyenne imprimée et la note, produites par `Bulletin.moyenneImprimee`
    et `Bulletin.noteHorsEchelle`, sont testées, et la génération du PDF) ; l'aspect
    à l'impression reste à vérifier à la main (`docs/VERIFICATION_MANUELLE.md`). Les
    avertissements de la grille de notes, du tableau de bord et de l'écran des
    appréciations ne sont pas couverts par un test d'écran (leur logique l'est :
    `echelleDepassable`, appréciations vides, établissement).
63. Changer de formule sur l'année courante recalcule immédiatement tout (les
    résultats ne sont jamais stockés : règle 3) ; les bulletins déjà exportés en PDF ne
    changent pas, il faut les générer de nouveau.

## Formules de calcul écrites par l'administrateur

Ces règles s'ajoutent au modèle GESCO ci-dessus (règles 1 à 63). **Sans formules
activées, rien ne change** : le cycle suit le modèle GESCO, comme avant.

### Principe

64. **Où** : Paramètres > **Formules de calcul**. Pour chaque cycle (maternelle,
    primaire, collège, lycée, et « Autres classes » pour les classes sans cycle),
    l'administrateur choisit « Modèle GESCO » ou « Mes formules ». Avec « Mes
    formules », il écrit **une formule par période** (semestre, trimestre ou
    composition, selon le calendrier du cycle) et **une formule pour l'année**.
    Seul un administrateur (permission « gérer les paramètres ») peut les modifier.
65. **Par année et par cycle** : les formules sont enregistrées avec le calendrier du
    cycle, donc **propres à l'année scolaire**. Modifier les formules d'une année ne
    change jamais les résultats des années passées. Aucune migration : une année
    existante n'a pas de formules, donc reste sur le modèle GESCO.
66. **Ce que la formule reçoit** : la **moyenne de l'élève pour un mois** (règle 8 :
    somme des notes × coefficients ÷ somme des coefficients, notes absentes ou
    dispensées exclues) ; pour la note d'une matière, la note de la matière ce
    mois-là. La formule de l'année reçoit les **moyennes de période déjà arrondies au
    centième** (règle 11). Le calcul de la moyenne d'un mois n'est pas modifiable ici
    (la pondération se règle dans Paramètres > Périodes).
67. **Étendue** : les formules remplacent le modèle GESCO pour les **périodes du
    calendrier** et pour l'**année**. Les séquences (quand elles sont activées) et les
    mois ne changent pas : une séquence reste la moyenne simple de ses mois. Quand un
    cycle a des formules, le réglage « formule du semestre A / B / C » (Paramètres >
    Résultats) n'a plus d'effet sur ce cycle ; il reste enregistré et s'applique de
    nouveau si les formules sont retirées. Les seuils de mention, de décision et
    d'admission restent ceux de Paramètres > Résultats.

### Écriture d'une formule

68. **Nombres** : `2`, `0,5` ou `0.5`. **Opérations** : `+` `-` `*` `/` (aussi `×` et
    `÷`) et les parenthèses ; la multiplication et la division passent avant
    l'addition et la soustraction ; à priorité égale, de gauche à droite. Majuscules,
    minuscules et accents sont sans importance.
69. **Variables d'une formule de période** : les mois de la période (`octobre`,
    `novembre`, `décembre`, `janvier`, `février`, `mars`, `avril`, `mai`, `juin`), et
    `compo`, qui désigne le mois de composition de la période (janvier au semestre 1,
    juin au semestre 2 ; absent si la période n'a pas de composition). Un mois qui
    n'est pas dans la période est refusé. **Variables de la formule de l'année** :
    `P1`, `P2`... ou `S1`, `T1`, `C1` (la lettre est sans importance) pour la
    première, la deuxième... période.
70. **Fonctions** : `moy(a; b; c)` (moyenne ; aussi `moyenne`), `somme(a; b)`,
    `min(a; b)`, `max(a; b)`, `arrondi(x)` (arrondi au centième, le demi vers le
    haut). Les valeurs se séparent par un point-virgule ; une virgule entre deux
    chiffres est une virgule décimale (`moy(12,5)` vaut 12,5).
71. **Calcul exact** : les formules sont calculées en fractions d'entiers, sans
    nombre à virgule flottante. Seul le résultat final est arrondi, **au centième, le
    demi vers le haut**. Un résultat **négatif** n'est pas une moyenne : il est refusé
    à la validation quand il est possible, et donne « pas de moyenne » à l'exécution.
    Une division par zéro donne « pas de moyenne » ; si elle est certaine, elle est
    refusée à la validation.
72. **Notes manquantes : jamais zéro.** Une formule qui utilise une valeur absente (note
    non saisie, absent, dispensé) n'a **pas de résultat** (« — »), sauf à l'intérieur
    de `moy`, `somme`, `min` et `max`, qui ignorent les valeurs absentes (s'il n'en
    reste aucune, pas de résultat). ⚠ **Différence avec le modèle GESCO** : les formules
    A et B intégrées calculent avec les parties présentes (règle 57) ; une formule écrite
    `(2 * janvier + octobre + novembre + décembre) / 5` n'a pas de résultat dès qu'un
    mois manque. Pour tolérer l'absence d'un mois, l'écrire dans `moy(...)`. De même
    la formule de l'année `(S1 + S2) / 2` n'a pas de résultat tant que le semestre 2
    est vide, alors que le modèle GESCO retient alors le semestre 1 ; `moy(S1; S2)`
    reproduit le comportement du modèle.
73. **« Notes incomplètes »** : seuls les mois et les périodes que la formule utilise
    comptent. Une formule qui n'utilise pas juin ne rend pas l'année incomplète
    quand juin manque.

### Validation et test avant activation

74. **Rien n'est activé tant qu'une formule est incorrecte.** À chaque frappe, GESCO
    vérifie chaque formule et affiche, en français, ce qui ne va pas : formule vide,
    parenthèse oubliée ou en trop, opérateur oublié, fonction inconnue, nom qui n'est
    pas un mois, mois qui n'appartient pas à la période, période inexistante dans la
    formule de l'année, `compo` sans mois de composition, formule sans note, nombre
    trop long, moyenne qui pourrait être négative. Le bouton « Valider et activer »
    est désactivé tant qu'il reste une erreur. Le même contrôle est refait à
    l'enregistrement par la base de données, donc aucun écran ni import ne peut
    enregistrer une formule invalide.
75. **Test sur des notes fictives** : une zone propose des moyennes mensuelles
    inventées (modifiables ; case vide = pas de note) et calcule, avec les formules
    en cours d'écriture, la moyenne de chaque période et de l'année. Rien n'est
    enregistré. Les notes proposées au départ : octobre 12, novembre 13,5, décembre
    11, janvier 14, février 12,5, mars 15, avril 13, mai 12, juin 16.
76. **Dépassement de 20** : GESCO calcule la plus petite et la plus grande valeur que
    peut donner chaque formule quand les moyennes mensuelles vont de 0 à 20. Si une
    formule de période ou de l'année peut dépasser 20, un avertissement est affiché
    à l'écriture et, pour les moyennes concernées, GESCO applique **les mêmes règles que
    la formule C** (règles 59 et 60) : rien n'est tronqué, aucune mention, décision,
    seuil d'admission, couleur, taux de réussite ni appréciation automatique ; le rang
    est conservé ; la classe est mise à part dans les chiffres de l'établissement. ⚠ Ces
    bornes supposent que toutes les notes sont présentes ; une formule qui additionne
    des `moy` de valeurs de tailles très différentes peut, quand une note manque,
    dépasser une borne calculée.

### Modèles de départ

77. Pour ne pas écrire à partir de zéro, l'écran propose des modèles qui remplissent
    les champs (modifiables ensuite). À l'ouverture, le point de départ est le modèle
    **équivalent au calcul déjà en vigueur** pour le cycle (formule A, B ou C choisie
    pour l'année quand les périodes ont une composition, sinon la moyenne des mois).
    Ces modèles ne sont **pas présentés comme des règles officielles**.

    | Modèle | Période (exemple : semestre 1) | Année |
    |---|---|---|
    | Moyenne des mois | `moy(octobre; novembre; décembre; janvier)` (un seul mois : ce mois) | `moy(S1; S2)` |
    | Formule A | `(2 * janvier + arrondi(moy(octobre; novembre; décembre))) / 3` | `(S1 + S2) / 2` |
    | Formule B | `(2 * janvier + octobre + novembre + décembre) / 5` (÷ 6 au semestre 2) | `(S1 + S2) / 2` |
    | Formule C | `(2 * janvier + octobre + novembre + décembre) / 3` | `(S1 + S2) / 2` |

    Quand toutes les notes sont présentes, ces textes donnent exactement les mêmes
    résultats que les formules A, B et C intégrées (testé : 15,56 / 14,40 / 24,00 au
    semestre 1 et 14,78 / 13,70 / 25,00 pour l'année sur les données de
    `test/domain/moteur_formules_test.dart`). Avec une note manquante, ils diffèrent
    (règle 72).

### Années, droits, journal

78. **Activation et retour** : activer ou modifier des formules demande une
    confirmation qui rappelle que les moyennes de période et d'année, les rangs, les
    classements et les bulletins de l'année sont recalculés (aucune note n'est
    modifiée). « Revenir au modèle GESCO » retire les formules après confirmation.
    Les bulletins déjà exportés en PDF ne changent pas (règle 63).
79. **Année archivée** : les formules d'une année archivée ne peuvent plus être
    activées, modifiées ni retirées (refus par la base de données ; l'écran est en
    lecture seule, avec le message : « Cette année scolaire est archivée : ses formules
    de calcul ne peuvent plus être modifiées. Rouvrez l'année (Paramètres > Années
    scolaires) pour les changer. »). Les autres réglages du calendrier restent
    modifiables.
80. **Nouvelle année** : créer une année en copiant la précédente **recopie ses
    formules** avec le calendrier (contrairement à la formule A, B ou C, qui revient
    à A). Les deux années sont ensuite indépendantes.
81. **Journal** : chaque modification est inscrite au journal (« Collège : formules de
    calcul activées / modifiées / retirées (modèle GESCO) »). L'échange avec une autre
    base de données écrit les formules du cycle dans la description de la méthode de
    calcul.
82. **Calendrier et formules** : changer les périodes d'un cycle (Paramètres > Périodes)
    alors qu'il a des formules est refusé si les périodes ne correspondent plus aux
    formules (par exemple un mois déplacé hors d'une période qui l'utilise) : le
    message demande de corriger les formules ou de revenir au modèle GESCO.

### Limites

83. ⚠ **Ce qui n'existe pas** : une formule **par classe ou par matière** (la formule est
    celle du cycle) ; des modèles **enregistrés par l'utilisateur** pour les réutiliser ;
    des conditions (si... alors) ; des coefficients propres à la formule (les
    coefficients des matières s'appliquent dans la moyenne du mois, règle 36) ; un
    changement de la moyenne d'un mois. Les noms de variables inconnues sont rappelés
    sans accent ni majuscule dans les messages d'erreur (« decembr »).
84. **Tests (résultats attendus calculés à la main)** :
    `test/domain/formule_test.dart` (langage : priorités, décimales, fonctions, valeurs
    manquantes, messages d'erreur, bornes), `test/domain/formules_calcul_test.dart`
    (variables, modèles, validation, enregistrement JSON, compatibilité avec un
    calendrier sans formules), `test/domain/moteur_formules_test.dart` (équivalence avec
    les formules A, B, C, formules libres, notes manquantes, incomplet, dépassement de
    20, rangs), `test/data/calendrier_formules_depot_test.dart` (enregistrement par
    cycle, refus des formules invalides, année archivée, recopie, journal, droits),
    `test/app/formules_calcul_app_test.dart` (base de données → moyennes, classement,
    statistiques, bulletins, établissement), `test/ui/formules_ui_test.dart` (écran :
    modèles, erreurs, test, activation, retour, année archivée, lecture seule, téléphone).
