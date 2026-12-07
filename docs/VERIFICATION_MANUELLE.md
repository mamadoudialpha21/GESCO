# Vérification manuelle de GESCO

À faire une fois l'application lancée sur Windows (`flutter run -d windows`, ou
l'installateur produit par GitHub / le script PowerShell).

Les tests automatiques vérifient la logique et la base de données. **Cette liste
vérifie ce qu'ils ne voient pas : l'interface.** Cochez chaque ligne ; pour
toute ligne qui ne se passe pas comme décrit, notez le numéro et ce que vous
voyez (une capture d'écran aide beaucoup).

## A. Premier lancement

| # | Action | Résultat attendu |
|---|---|---|
| A0 | Lancer GESCO sur une machine neuve | Un premier écran propose **Créer un administrateur** ou **Utiliser sans compte** (voir la section M) ; choisir « Utiliser sans compte » pour continuer cette liste |
| A1 | Après ce choix | La fenêtre s'ouvre sur le **Tableau de bord** : « Établissement non renseigné », « Aucune année scolaire » |
| A2 | Regarder la barre du haut | Bouton « Créer l'année scolaire » à droite |
| A3 | Lire le cadre bleu en bas | Il indique le chemin du fichier de données (dossier `AppData`) |

## B. Années scolaires

| # | Action | Résultat attendu |
|---|---|---|
| B1 | Paramètres → Années scolaires → **Nouvelle année** | Le champ propose l'année en cours (ex. `2026-2027`) |
| B2 | Valider | L'année apparaît avec les étiquettes **Active** et **Affichée** ; le sélecteur du haut la montre |
| B3 | Créer `2026-2027` une seconde fois | Message rouge « existe déjà » |
| B4 | Créer un libellé vide | Message « obligatoire » |

## C. Établissement et logo

| # | Action | Résultat attendu |
|---|---|---|
| C1 | Établissement : saisir nom, adresse, téléphone, e-mail → **Enregistrer** | Message vert ; le nom apparaît sur le Tableau de bord |
| C2 | **Choisir un logo…** → un fichier PNG ou JPEG | Aperçu du logo dans le carré ; après **Enregistrer**, le logo s'affiche sur le Tableau de bord |
| C3 | Choisir une image de plus de 2 Mo | Message rouge « trop volumineux » ; le logo précédent est conservé |
| C4 | Renommer un fichier texte en `.png` et le choisir | Message rouge « doit être une image PNG ou JPEG » |
| C5 | **Retirer le logo** → Enregistrer | Le logo disparaît du Tableau de bord |

## D. Classes et matières

| # | Action | Résultat attendu |
|---|---|---|
| D1 | Classes et matières → **Ajouter** une classe `10e A`, niveau `10e année` | La classe apparaît à gauche et est sélectionnée |
| D2 | Ajouter une classe `10E a` | Message rouge « existe déjà » (la casse est ignorée) |
| D3 | Ajouter les matières : Mathématiques `4`, Français `3`, Anglais `2` | Les 3 matières s'affichent ; **Total des coefficients : 9** |
| D4 | Ajouter une matière avec le coefficient `2,5` puis `2.5` | Les deux saisies sont acceptées ; l'affichage est « 2,5 » |
| D5 | Ajouter une matière avec le coefficient `0`, puis `abc`, puis `100` | Message « Coefficient invalide » à chaque fois |
| D6 | Ajouter une matière `mathématiques` (minuscule) | Message rouge « existe déjà » |
| D7 | Flèches ↑ ↓ à gauche d'une matière | L'ordre change et reste après rechargement |
| D8 | Modifier le coefficient d'une matière | Le total se met à jour |
| D9 | Créer une classe `10e B`, **Copier depuis une autre classe…** → `10e A` | Les matières de `10e A` sont copiées avec leurs coefficients |
| D10 | Supprimer une matière (confirmation demandée) | Elle disparaît |
| D11 | Supprimer la classe `10e B` (confirmation demandée) | Elle disparaît avec ses matières |
| D12 | Créer 15 matières dans une classe | Aucune limite n'apparaît |

## E. Plusieurs années

| # | Action | Résultat attendu |
|---|---|---|
| E1 | Années scolaires → **Nouvelle année** `2027-2028`, cocher « Reprendre les classes… » depuis `2026-2027` | L'année est créée (non active) |
| E2 | Sélecteur du haut → `2027-2028` | Une étiquette orange « Année non active » apparaît ; les classes et matières de `2026-2027` sont présentes |
| E3 | Dans `2027-2028`, changer un coefficient | Dans `2026-2027`, ce coefficient n'a **pas** changé |
| E4 | **Rendre active** `2027-2028` | L'étiquette Active passe à cette année |
| E5 | Supprimer `2027-2028` (active) | Le bouton n'existe pas pour l'année active |
| E6 | Supprimer `2026-2027` (contient des classes) | Message rouge « contient 1 classe » |

## F. Mentions et décisions

| # | Action | Résultat attendu |
|---|---|---|
| F1 | Ouvrir l'onglet | Admission `10,00`, bon `12,00`, mentions Passable → Excellent |
| F2 | Mettre l'admission à `9,5` → **Enregistrer** | Message vert ; en changeant d'onglet puis en revenant, `9,50` est conservé |
| F3 | Saisir `abc` comme seuil → Enregistrer | Message rouge, rien n'est enregistré |
| F4 | Deux mentions avec le même seuil → Enregistrer | Message rouge « seuil en double » |
| F5 | Retirer le palier à `0,00` des décisions → Enregistrer | Message rouge « prévoir un palier à 0,00 » |
| F6 | **Valeurs par défaut** | Les champs reprennent les valeurs d'origine ; rien n'est enregistré avant d'avoir cliqué sur Enregistrer |
| F7 | Changer d'année dans le sélecteur | Les seuils affichés sont ceux de cette année (indépendants) |

## G. Inscriptions

Prérequis : l'année `2026-2027` avec les classes `10e A` et `10e B` (section D).
Règles détaillées : `docs/REGLES_INSCRIPTIONS.md`.

| # | Action | Résultat attendu |
|---|---|---|
| G1 | Menu **Inscriptions** | Liste vide, « Aucun élève inscrit pour cette année scolaire », compteur `0 élève` |
| G2 | **Inscrire un élève** | Formulaire ; matricule proposé `2026-0001` ; la première classe est présélectionnée ; le nom a le curseur |
| G3 | Cliquer **Enregistrer** sans rien saisir | Encadré rouge sous le formulaire : nom, prénom et sexe obligatoires ; le formulaire reste ouvert |
| G4 | Saisir `Diallo`, `Aminata`, sexe **Féminin**, date `05/03/2011` → **Enregistrer** | Le formulaire se ferme, message vert, l'élève apparaît : `DIALLO Aminata`, avec matricule, classe et date de naissance |
| G5 | **Inscrire un élève** en remplaçant le matricule proposé par celui d'un élève déjà inscrit (par exemple `2026-0001`) → Enregistrer | Message rouge « déjà utilisé » ; le formulaire **reste ouvert avec toute la saisie** (rien à retaper) |
| G6 | Date `31/02/2011` | Message rouge sous le champ date ; rien n'est enregistré |
| G7 | Icône calendrier du champ date, choisir une date | Le champ se remplit au format `JJ/MM/AAAA` |
| G8 | Date de naissance dans le futur | Message rouge « ne peut pas être dans le futur » |
| G9 | **Ajouter une photo…**, choisir un PNG ou JPEG de moins de 1 Mo | Aperçu rond ; bouton « Retirer » disponible |
| G10 | Choisir une image de plus de 1 Mo, ou un fichier texte renommé en `.png` | Message rouge dans le formulaire (« trop volumineux » / « doit être une image PNG ou JPEG ») ; l'ancienne photo est conservée |
| G11 | **Enregistrer et ajouter un autre** (avec nom, prénom, sexe saisis) | Message vert « 1 élève enregistré pendant cette saisie » ; formulaire vidé (classe conservée) ; matricule suivant proposé ; le bouton Annuler devient **Fermer** |
| G12 | Inscrire ainsi une dizaine d'élèves, répartis dans `10e A` et `10e B` | Tous apparaissent dans la liste, triés par nom puis prénom |
| G13 | Recherche : `diallo`, `AMINATA`, `aminata diallo`, `diallo aminata`, un matricule | Mêmes résultats quelle que soit la casse ou l'ordre des mots ; compteur `x élèves sur y` |
| G14 | Recherche avec accent : saisir `zoe` (si un élève s'appelle `Zoé`), ou `eloi` pour `Éloi` | L'élève est trouvé |
| G15 | Croix dans le champ de recherche | La recherche est effacée, toute la liste revient |
| G16 | Filtre **Classe** : choisir `10e A` | Seuls ses élèves ; les nombres entre parenthèses correspondent aux effectifs |
| G17 | Cliquer sur une ligne | Fiche complète : photo, matricule, classe, sexe, date et **âge**, lieu, parents, contact, adresse |
| G18 | Depuis la fiche : **Modifier**, changer l'adresse → **Enregistrer** | Message vert ; la fiche rouverte montre la nouvelle adresse |
| G19 | Modifier, **Retirer** la photo et vider la date de naissance → Enregistrer | Photo et date disparaissent de la fiche |
| G20 | Modifier : changer la classe (l'élève n'a pas de note) | Il apparaît dans la nouvelle classe |
| G21 | Menu `⋮` d'une ligne → **Supprimer** | Confirmation rouge ; après validation, message vert et l'élève disparaît |
| G22 | Paramètres → Classes : supprimer une classe qui contient des élèves | Message rouge « n élèves y sont inscrits » ; après avoir retiré les élèves, la suppression réussit |
| G23 | Années scolaires → créer `2027-2028` ; la sélectionner ; **Inscriptions → Réinscrire…** | Liste des élèves de `2026-2027` ; la classe de destination est à choisir |
| G24 | **Tout sélectionner**, retirer un élève, **Réinscrire (n)** | Message vert « n élèves réinscrits » ; ils apparaissent dans `2027-2028` **et** toujours dans `2026-2027` |
| G25 | **Réinscrire…** de nouveau dans `2027-2028` quand tous le sont | Message « Aucun élève à réinscrire… » |
| G26 | Sans année scolaire, ou dans une année sans classe : menu Inscriptions | Message explicatif et bouton **Ouvrir les paramètres** |
| G27 | Tableau de bord | La tuile « Élèves inscrits » est exacte ; l'étape « Inscrire les élèves » est cochée ; avant la première inscription, un bouton « Inscrire les élèves » y mène |
| G28 | Redimensionner la fenêtre en dessous de 760 px | Le menu du bas contient 4 entrées (Accueil, Inscriptions, Notes, Paramètres) ; le formulaire reste utilisable (sous environ 570 px de large, ses champs passent sur une seule colonne) |

Le changement de classe refusé quand l'élève a des notes, et la suppression d'un
élève qui a des notes (double confirmation), se vérifient après la section I
(lignes I16 et I17).

## H. Persistance et fonctionnement hors ligne

| # | Action | Résultat attendu |
|---|---|---|
| H1 | **Fermer complètement GESCO**, puis le relancer | Établissement, logo, années, classes, matières, seuils, **élèves et leurs photos** et **notes** sont tous conservés |
| H2 | Couper le Wi-Fi / débrancher le câble réseau, refaire quelques actions (B, C, D, G) | Tout fonctionne, aucune erreur réseau |
| H3 | Redimensionner la fenêtre en dessous de 760 px de large | Le menu passe en bas de l'écran |
| H4 | Ouvrir le dossier indiqué sur le Tableau de bord | Le fichier `gesco.db` existe |

## I. Saisie des notes

À faire avec les classes, matières et élèves des sections précédentes. Prévoir au
moins une classe avec 3 élèves et 2 matières (coefficients différents).

| # | Action | Résultat attendu |
|---|---|---|
| I1 | Menu **Notes** | Choix de la classe, puces Octobre → Juin, Trimestre 1/2/3 et Année ; tableau avec un élève par ligne et une matière par colonne (coefficient sous le nom) |
| I2 | Cliquer sur une case, taper `14,5`, **Entrée** | La note s'affiche `14,50` ; la case de l'élève suivant s'ouvre ; « Enregistré automatiquement » apparaît en haut |
| I3 | Saisir une note pour chaque matière d'un même élève | Sa **moyenne** apparaît tout de suite, en vert / orange / rouge ; elle est pondérée par les coefficients (ex. 12,5 × coef 4 et 9 × coef 3 → 11,00) |
| I4 | Saisir des notes pour plusieurs élèves | Les **rangs** (1er, 2e…) se mettent à jour ; deux moyennes égales donnent « ex æquo » ; la ligne grisée du bas donne la moyenne de la classe par matière |
| I5 | Taper `A` dans une case | Elle affiche `ABS`, en gris ; la moyenne de l'élève ne baisse pas ; une étoile orange `*` apparaît à côté de sa moyenne |
| I6 | Taper `D` dans une case | Elle affiche `DISP` |
| I7 | Taper `0` | La case affiche `0,00` et **compte** dans la moyenne |
| I8 | Vider une case déjà remplie, puis Entrée | La case redevient vide (pas de 0) et la moyenne est recalculée |
| I9 | Taper `25`, puis Entrée | Case encadrée en rouge, message « dépasse 20 », rien n'est enregistré ; corriger en `15` puis Entrée enregistre |
| I10 | Taper `abc`, puis Entrée | Message « n'est pas une note valide… » |
| I11 | Taper `14` et attendre une seconde **sans rien valider** | « Enregistré automatiquement » apparaît quand même |
| I12 | Taper une note puis cliquer directement sur une autre case | La première note est enregistrée, la seconde case s'ouvre |
| I13 | **Tab**, **Maj+Tab**, flèches haut / bas, **Échap** | Déplacements décrits dans `REGLES_NOTES.md` ; Échap abandonne la frappe non enregistrée |
| I14 | Changer de mois (Novembre) puis revenir à Octobre | Les notes d'octobre sont intactes ; novembre est vide ; l'avancement « x / y cases » est juste |
| I15 | **Fermer complètement GESCO**, relancer, rouvrir Notes | Toutes les notes sont là, y compris la dernière tapée juste avant la fermeture |
| I16 | Inscriptions → modifier un élève qui a des notes : changer sa classe | Refusé avec un message clair ; la classe reste inchangée |
| I17 | Inscriptions → supprimer un élève qui a des notes | Double confirmation ; après validation, il disparaît avec ses notes |
| I18 | Puces **Trimestre 1** puis **Année** | Moyennes calculées, rang, mention, décision ; aucune case modifiable ; trimestre 1 = moyenne des mois d'octobre à décembre saisis |
| I19 | Paramètres → modifier le coefficient d'une matière, revenir à Notes | Les notes sont inchangées ; les moyennes sont recalculées avec le nouveau coefficient |
| I20 | Classe sans matière / sans élève : menu Notes | Message explicatif et bouton vers Paramètres / Inscriptions |
| I21 | Tableau de bord | Tuile « Notes saisies » exacte ; étape « Saisir les notes » cochée ; bouton « Saisir les notes » dans le bandeau |
| I22 | Fenêtre étroite (moins de 760 px) | Le tableau défile horizontalement (glisser avec la souris ou le doigt, ou Maj + molette) ; la colonne des noms reste visible |

## J. Cycles, programmes et calcul par cycle (version 0.5.0)

| # | Action | Résultat attendu |
|---|---|---|
| J1 | Paramètres → **Cycles et programmes** | Quatre cycles proposés (Maternelle, Primaire, Collège, Lycée) ; au lycée, trois options SM, SE, SS |
| J2 | Choisir **Primaire**, **Ajouter une matière** (nom, coefficient) | La matière apparaît dans la liste ; le message dit combien de classes l'ont reçue ; ouvrir une classe primaire de Paramètres → Classes et matières : la matière y est |
| J3 | **Ajouter une classe** depuis ce même écran | La classe est créée avec toutes les matières du cycle |
| J4 | Lycée → option **SM** : ajouter une matière | Seules les classes SM la reçoivent, pas les classes SE ni SS |
| J5 | Modifier le coefficient d'une matière du programme | Il change dans toutes les classes du cycle ; une matière qui a déjà des notes n'est jamais retirée d'une classe |
| J6 | Paramètres → **Périodes** : cycle Primaire | Méthode « 3 compositions » (décembre, mars, juin) ; cycle Collège : « mois + compositions + semestres » ; l'option « moyenne simple » ignore les coefficients |
| J7 | Notes : classe primaire | Seuls décembre, mars et juin sont proposés (Compo 1, 2, 3) |
| J8 | Notes : classe de collège, saisir octobre, novembre, décembre, janvier pour deux élèves | Résultats → **Semestre 1** : moyenne = (2 × janvier + moyenne d'octobre, novembre, décembre) ÷ 3 ; refaire le calcul à la main sur un élève |
| J8b | Paramètres → **Résultats** → « Formule de la moyenne de semestre » : A est cochée par défaut ; saisir octobre 14, novembre 15,33, décembre 16, janvier 18 pour un élève (une seule matière) | Résultats → Semestre 1 : **17,04** en formule A ; choisir B, enregistrer (confirmation demandée) : **16,27** ; choisir C : **27,11**, avec le bandeau orange « peuvent dépasser 20 », sans mention, sans décision, « Admis / non admis » et taux affichés « — » |
| J8c | Bulletin du semestre 1 sous la formule C | La moyenne générale s'imprime « 27,11 » sans « / 20 », avec la note sous la synthèse ; aucune mention ni décision calculée |
| J8d | Archiver l'ancienne année (une autre année étant active), puis ouvrir Paramètres → Résultats sur l'ancienne année | Message « Année archivée… », tous les champs et la formule sont grisés ; rouvrir l'année permet de modifier de nouveau |
| J9 | Résultats → **Année entière** | Moyenne annuelle = (semestre 1 + semestre 2) ÷ 2 |
| J10 | Résultats → Bulletins : mois, semestre, année ; « Toute la classe » puis un seul élève | PDF créés ; le bulletin de semestre montre les moyennes de chaque mois et du semestre ; le titre du bulletin d'une composition est « Bulletin de la composition… » |
| J11 | Résultats → **Classement** (PDF) pour un mois, un semestre et l'année | Classement par ordre de mérite, ex æquo avec le même rang |
| J12 | Imprimer un bulletin sur papier | Une page A4 par élève, rien de coupé |

## K. Échange avec une autre base de données

| # | Action | Résultat attendu |
|---|---|---|
| K1 | Fichiers Excel → Exporter → carte **Échange avec une autre base de données** → Créer | Un classeur `Echange_base_de_donnees_…xlsx` et un `.json` sont créés dans Documents\GESCO |
| K2 | Ouvrir le classeur dans Excel | Première feuille LISEZ-MOI ; une feuille par table (etablissement, classes, matieres, eleves, notes, moyennes, moyennes_matieres, methodes_calcul, periodes) |
| K3 | Comparer la feuille `moyennes` avec l'écran Résultats pour un élève | Mêmes moyennes, mêmes rangs |
| K4 | Décocher JSON et le détail par matière | Un seul fichier ; la feuille `moyennes_matieres` ne contient que les titres |

## L. Impression directe, aperçu, téléphone et tablette (version 0.5.0)

Ces lignes n'ont **jamais été essayées** : l'APK est compilé par GitHub et
l'interface est testée par des tests automatiques (avec un faux service
d'impression), mais aucun téléphone ni aucune imprimante n'a été utilisé. À faire
sur un vrai PC Windows (L1 à L6) puis sur un vrai téléphone ou une vraie tablette
Android (L7 à L20).

### Impression directe avec aperçu (Windows)

| # | Action | Résultat attendu |
|---|---|---|
| L1 | Résultats → Bulletins → créer un bulletin → **Aperçu et impression** | Une page « Aperçu · nom du fichier » s'ouvre avec les pages du PDF, lisibles, dans l'ordre |
| L2 | Dans l'aperçu, **Imprimer** | La boîte d'impression de Windows s'ouvre ; choisir une vraie imprimante (ou « Microsoft Print to PDF ») : une page A4 par élève, rien de coupé |
| L3 | Dans la boîte d'impression, annuler | Message « Impression annulée. » ; rien d'imprimé |
| L4 | Imprimer pour de bon | Message « Document envoyé à l'impression. » et la feuille sort |
| L5 | Notes → **Fiche de notes** → créer → **Aperçu et impression** | Même aperçu ; la fiche s'imprime lisiblement (colonnes de notes vides pour la saisie à la main) |
| L6 | Le bouton **Ouvrir le dossier** (et le PDF créé dans Documents\GESCO) | Toujours présents ; l'export PDF n'a pas disparu au profit de l'impression |

### Interface sur téléphone (largeur inférieure à 600 px)

| # | Action | Résultat attendu |
|---|---|---|
| L7 | Installer l'APK (téléchargé depuis l'onglet Actions de GitHub, élément **GESCO-apk-android**) ; autoriser l'installation hors Play Store | GESCO s'installe sous le nom « GESCO » ; il s'ouvre sans demander d'accès à Internet |
| L8 | Regarder le bas de l'écran | Barre de navigation : Tableau de bord, Inscriptions, Notes, Résultats, **Plus** ; **Plus** ouvre la liste des autres pages (Fichiers Excel, Paramètres, Sécurité) |
| L9 | Ouvrir une page de **Plus** puis revenir | **Plus** reste sélectionné tant qu'on est sur une de ces pages |
| L10 | Notes : regarder l'en-tête (classe, mois, résumé) | Les boutons et statistiques sont sur **une seule ligne qui défile** de gauche à droite, le tableau garde la place |
| L11 | Notes : toucher une case | Le clavier **numérique** s'ouvre avec la virgule ; les boutons **Absent**, **Dispensé**, **Effacer**, la flèche ↑ (élève précédent) et **Suivant** apparaissent sous le tableau, avec le nom de l'élève et la matière |
| L12 | Pendant la saisie, regarder l'écran | Le choix de la classe, du mois et le résumé sont **masqués** (seule la ligne « Enregistré automatiquement » reste) ; quand le clavier se ferme ils reviennent, et la case ouverte n'est pas perdue |
| L13 | Taper une note, **Suivant**, **Absent** sur une autre case, **Effacer** une troisième | Note enregistrée ; « ABS » dans la case absente ; case vide remise à vide ; **aucun zéro** n'est créé pour une case vide ou absente |
| L14 | Paramètres → Établissement : choisir un logo | L'aperçu du logo et les boutons passent **à la ligne** (rien ne dépasse de l'écran) |
| L15 | Faire pivoter le téléphone, ou ouvrir sur une tablette | Menu réduit sur le côté à partir de 600 px, menu complet à partir de 1024 px ; rien ne déborde ; la grille de notes défile avec le doigt |

### Fichiers sur Android

| # | Action | Résultat attendu |
|---|---|---|
| L16 | Résultats → Bulletins → créer un bulletin | Pas de bouton « Ouvrir le dossier » (impossible sur Android) ; boutons **Partager** et **Aperçu et impression** présents |
| L17 | **Partager** | La feuille de partage du téléphone s'ouvre (WhatsApp, Gmail, Drive...) ; le PDF arrive intact chez le destinataire |
| L18 | Ouvrir un PDF créé (bouton d'ouverture du fichier) | S'ouvre dans l'application PDF du téléphone ; s'il n'y en a pas, la feuille de partage s'ouvre à la place |
| L19 | **Aperçu et impression** → Imprimer | La boîte d'impression d'Android s'ouvre (service d'impression installé, ou « Enregistrer au format PDF ») |
| L20 | Sécurité → Sauvegardes : créer une sauvegarde | Pas de dossier externe ni de clé USB proposés ; un texte explique que la sauvegarde est dans l'espace de l'application ; **Partager** la copie vers Drive/WhatsApp/ordinateur avant de désinstaller l'application |

> Rappel : la désinstallation de GESCO sur Android **efface ses données**.
> Partagez une sauvegarde hors du téléphone avant toute désinstallation, et
> après une réinstallation, restaurez-la depuis Sécurité → Sauvegardes.

## M. Accès : administrateur ou sans compte (`docs/ACCES_ET_COMPTES.md`)

| # | Action | Résultat attendu |
|---|---|---|
| M1 | Premier lancement sur une machine neuve | Deux choix : **Créer un administrateur** et **Utiliser sans compte** |
| M2 | **Utiliser sans compte**, puis **Annuler** dans la confirmation | Rien ne change, le choix reste à faire |
| M3 | **Utiliser sans compte**, confirmer | GESCO s'ouvre ; l'en-tête affiche « Sans compte » |
| M4 | Fermer GESCO, le rouvrir | Il s'ouvre **directement**, sans identifiant ni mot de passe |
| M5 | Créer une classe et un élève, puis Sécurité → **Créer un administrateur…** | Un code de récupération s'affiche **une seule fois** ; on ne peut continuer qu'en cochant « J'ai noté ce code » |
| M6 | Fermer, rouvrir | La connexion est maintenant exigée ; un mauvais mot de passe est refusé avec un message clair |
| M7 | Se connecter, regarder les classes et les élèves créés en M5 | Tout est là, rien n'a été perdu |

## N. Bulletins « Modèle Guinée »

Préparer une classe avec les données de la section Q (ou les vôtres).

| # | Action | Résultat attendu |
|---|---|---|
| N1 | Paramètres → Établissement → bloc **Bulletin « Modèle Guinée »** : remplir code du ministère, IRE, DEP/DCE, ville, titre du signataire | Les champs s'enregistrent ; une ligne laissée vide ne sera pas imprimée |
| N2 | Couleur de l'en-tête du tableau : saisir `#C2258F`, puis `rouge` | `#C2258F` accepté ; `rouge` refusé avec « Couleur non valide » |
| N3 | Résultats → **Bulletins** → style **Modèle Guinée**, bulletin mensuel d'un élève | Le PDF s'ouvre ; en-tête (ministère, IRE, DEP/DCE), tableau à la couleur choisie, notes, moyenne, rang, signature |
| N4 | Comparer avec `docs/modele_bulletin_mensuel.jpg` | Même organisation ; **notez toute différence** (position, mots, couleurs) |
| N5 | Bulletin d'un élève **absent** dans une matière, **dispensé** dans une autre | Les mots **ABS** et **DISP** sont imprimés à la place de la note ; la matière est exclue de la moyenne |
| N6 | Bulletin d'un élève sans aucune note, ou avec une case vide | La case reste **vide** : jamais « 0 » ; pas de rang pour l'élève sans note |
| N7 | Bulletin de semestre et bulletin annuel | Une colonne par mois ou par semestre ; la moyenne et le rang de chaque colonne sont au pied du tableau |
| N8 | Bulletins de toute la classe | Un seul PDF, une page par élève |
| N9 | Imprimer un bulletin sur papier A4 | Rien n'est coupé ; logo, signature et cachet lisibles (**à vérifier sur papier**) |

## O. Coefficients modifiés en cours d'année, archivage

| # | Action | Résultat attendu |
|---|---|---|
| O1 | Saisir les notes d'octobre d'une classe, puis Paramètres → Classes et matières → modifier le coefficient d'une matière | La fenêtre demande **« Appliquer le nouveau coefficient à partir de »** un mois |
| O2 | Choisir novembre, valider | Message de confirmation ; les moyennes d'**octobre n'ont pas bougé** (ancien coefficient) |
| O3 | Saisir des notes de novembre | Novembre est calculé avec le **nouveau** coefficient |
| O4 | Ouvrir le bulletin d'octobre puis celui de novembre | Chacun garde le coefficient de son mois |
| O5 | Archiver une matière (**Archiver à partir de** un mois) | Message « Matière … archivée à partir de … » ; ses anciennes notes restent visibles et comptent pour les mois d'avant |
| O6 | **Restaurer** la matière archivée | Message « Matière … restaurée à partir de … » |

## P. Export CSV

| # | Action | Résultat attendu |
|---|---|---|
| P1 | Menu **Fichiers Excel** → carte **Export CSV** | La liste « Que voulez-vous exporter ? » propose Élèves, Classes, Matières et coefficients, Notes, Moyennes, Classements, Résultats annuels, Année complète ; une phrase décrit chaque choix |
| P2 | **Créer le fichier CSV** pour « Élèves » | Message « Fichier CSV créé : Élèves, N lignes. » ; le fichier est dans Documents\GESCO |
| P3 | Ouvrir le .csv dans **Microsoft Excel** | Les colonnes sont bien séparées, les accents sont corrects, les nombres décimaux ont une virgule (15,20). **Notez** tout matricule dont Excel supprime des zéros ou qu'il transforme en date |
| P4 | Exporter « Moyennes » après avoir saisi des notes | Une ligne par élève et par période ; l'élève sans note a une moyenne et un rang **vides**, jamais 0 |
| P5 | Exporter « Année complète » | Un **dossier** contenant un fichier par table et un fichier LISEZ-MOI.txt |
| P6 | Exporter « Notes » sur une année sans note | Message clair « Rien à exporter » (pas de fichier vide) |

## Q. Parcours complet à la main (mêmes données que le test automatique)

Le test `test/app/parcours_complet_test.dart` suit ce parcours sur une base vide et
vérifie les chiffres ci-dessous. Le refaire **à la main**, sur une machine neuve ou
un dossier de données vide, vérifie ce qu'un test ne voit pas : l'interface, le
papier, Excel.

Classe **10e A** ; matières Mathématiques (coefficient 4), Français (3), Anglais (2) ;
mois **octobre**.

| Élève | Maths | Français | Anglais | Moyenne attendue |
|---|---|---|---|---|
| BARRY Mamadou (M) | 12 | 15 | 10 | **12,56** |
| DIALLO Aminata (F) | 15 | 13 | 17 | **14,78** |
| CAMARA Fatou (F) | **Absente** | 16 | 14 | **15,20** (pas 8,44 : l'absence n'est pas un zéro) |
| SOW Ibrahima (M) | **Dispensé** | *(vide)* | 9 | **9,00** |
| KEITA Salif (M) | *(vide)* | *(vide)* | *(vide)* | aucune moyenne, aucun rang |

| # | Action | Résultat attendu |
|---|---|---|
| Q1 | Établissement, année `2026-2027`, classe `10e A`, trois matières avec leurs coefficients, les cinq élèves | Tout apparaît ; effectif 5 (2 filles, 3 garçons) |
| Q2 | Notes → **Fiche de notes** de la classe → imprimer sur papier | Une fiche par matière, les cinq noms, des colonnes vides pour écrire à la main (**à vérifier sur papier**) |
| Q3 | Saisir les notes du tableau ; pour Mamadou en anglais, saisir 8 puis corriger en 10 ; pour Ibrahima en français, saisir 5 puis effacer la case | Les moyennes s'affichent comme dans la dernière colonne ; la case effacée est vide, pas 0 |
| Q4 | Résultats → Octobre | Rangs : Fatou 1ᵉʳᵉ, Aminata 2ᵉ, Mamadou 3ᵉ, Ibrahima 4ᵉ ; Salif sans rang, en fin de liste |
| Q5 | Mentions et décisions | Fatou et Aminata : **Bien** ; Mamadou : **Assez bien** ; Ibrahima : aucune mention, **Non admis(e)** |
| Q6 | Statistiques de la classe | 4 élèves évalués, 3 admis, 1 non admis, taux de réussite **75,00 %**, moyenne de la classe **12,89**, meilleure **15,20**, plus faible **9,00** |
| Q7 | Bulletins de la classe, style « Modèle Guinée » puis un autre style | 5 pages ; Fatou : **ABS** en maths ; Ibrahima : **DISP** en maths, case vide en français ; Salif : aucune moyenne |
| Q8 | Moyenne de la classe par matière, sur les bulletins | Maths **13,50** ; Français **14,67** ; Anglais **12,50** |
| Q9 | Exports Excel (notes par classe, octobre) et CSV (moyennes), ouverts dans Excel | Mêmes moyennes ; Salif sans moyenne ni zéro |
| Q10 | Sécurité → Sauvegardes → **créer une sauvegarde** ; ensuite ajouter un sixième élève et mettre 20 à Mamadou en maths (sa moyenne devient **16,11**) | La sauvegarde apparaît dans la liste |
| Q11 | Fermer GESCO, le rouvrir | Six élèves, Mamadou à 16,11 : rien n'a été perdu |
| Q12 | **Restaurer** la sauvegarde du Q10 | GESCO redémarre ; cinq élèves, Mamadou à **12,56** ; une copie de sécurité a été faite avant la restauration |
| Q13 | Paramètres → Années → **Nouvelle année** `2027-2028` en copiant `2026-2027` | La classe `10e A` et ses trois matières avec coefficients 4, 3, 2 sont reprises ; **aucun élève ni note** |
| Q14 | Réinscrire Aminata dans `2027-2028` | Elle n'a aucune moyenne dans la nouvelle année ; dans `2026-2027` elle garde **14,78** |

## R. Formules de calcul de l'administrateur (`docs/REGLES_DE_CALCUL.md`, règles 64 à 84)

Les tests automatiques vérifient le langage, la validation, le moteur, la base de
données et l'écran ; **rien de cela n'a été essayé avec un vrai clavier, une vraie
souris ni un vrai téléphone.** Tous les chiffres ci-dessous sont calculés à la main.

| # | Action | Résultat attendu |
|---|---|---|
| R1 | Paramètres → onglet **Formules de calcul** | Le cycle **Primaire** est sélectionné, « Modèle GESCO » est coché, une phrase décrit le calcul des compositions et précise que ce n'est pas une règle officielle |
| R2 | Cliquer **Mes formules** | Quatre champs : Compo 1 `décembre`, Compo 2 `mars`, Compo 3 `juin`, année `moy(C1; C2; C3)` ; la zone de test affiche **11,00 / 15,00 / 16,00** et « Année : **14,00** » |
| R3 | Dans Compo 1, écrire `(2 *` | Un message rouge **en français** sous le champ ; « Compo 1 : pas de moyenne » dans le test ; le bouton « Valider et activer les formules » est **grisé** |
| R4 | Dans Compo 1, écrire `juin`, puis `décembr` | Messages : « juin » n'appartient pas à cette période ; « decembr » n'est pas un mois (le bouton reste grisé) |
| R5 | Remettre `décembre`. Dans le test, mettre décembre à 8 | Compo 1 : **8,00** ; année **13,00** (= (8 + 15 + 16) ÷ 3) |
| R6 | Vider la case de mars dans le test | « Compo 2 : pas de moyenne » (jamais 0) ; année **12,00** (= (8 + 16) ÷ 2) |
| R7 | Cliquer dans le champ de l'année, effacer, puis cliquer les boutons d'aide `moy(`, `C1`, `; `, `C2`, `)` | Le texte s'insère au bon endroit : `moy(C1; C2)` |
| R8 | Écrire l'année `(C1 + C2 + 2 * C3) / 4`, **Valider et activer** | Une confirmation rappelle que les moyennes sont recalculées ; confirmer : message « Formules activées (Primaire) » ; le bouton **Revenir au modèle GESCO** apparaît |
| R9 | Classe primaire avec Maths 12 en décembre, 16 en mars, 20 en juin → Résultats → **Année entière** | **17,00** (= (12 + 16 + 2 × 20) ÷ 4), et non 16,00 (modèle GESCO) |
| R10 | Cycle **Collège**, **Mes formules** | Semestre 1 : `(2 * janvier + arrondi(moy(octobre; novembre; décembre))) / 3` ; année `(S1 + S2) / 2` ; test : **13,39 / 15,04 / 14,22** |
| R11 | Cliquer le modèle **Formule C** | Bandeau orange « peut donner des moyennes supérieures à 20 » ; test : **21,50 / 28,17 / 24,84** |
| R12 | Cliquer le modèle **Formule B**, remplacer l'année par `moy(S1; S2)`, activer. Une classe de collège, une matière, un élève : octobre 14, novembre 15,33, décembre 16, janvier 18 → Résultats → Semestre 1 | **16,27** (formule B écrite), identique à la formule B intégrée ; l'année vaut aussi 16,27 |
| R13 | Même élève : choisir le modèle **Formule C**, activer ; Résultats → Semestre 1 puis Bulletin du semestre | **27,11**, bandeau « peuvent dépasser 20 », ni mention ni décision ; le bulletin imprime 27,11 sans « / 20 » avec une note (**à vérifier sur papier**) |
| R14 | **Revenir au modèle GESCO** (collège), confirmer | Message « Modèle GESCO rétabli » ; Résultats → Semestre 1 : **17,04** (formule A du modèle) |
| R15 | Remettre une formule sur le collège, puis Paramètres → Années : créer `2027-2028` **en copiant** `2026-2027`, ouvrir Formules de calcul sur la nouvelle année | Les formules du collège sont **recopiées** ; en modifier une dans la nouvelle année ne change pas l'ancienne |
| R16 | Archiver l'ancienne année (une autre étant active), l'afficher, ouvrir Formules de calcul | Bandeau « Cette année scolaire est archivée : ses formules de calcul ne peuvent plus être modifiées… », champs et boutons grisés ; le test sur notes fictives reste utilisable ; rouvrir l'année permet de modifier |
| R17 | Se connecter avec un compte **sans** le droit de gérer les paramètres | Bandeau « Seul un administrateur peut modifier les formules de calcul », lecture seule |
| R18 | Paramètres → **Périodes** (collège) : déplacer un mois utilisé par une formule, enregistrer | Refus avec un message qui indique d'ouvrir « Formules de calcul » pour corriger ou revenir au modèle GESCO |
| R19 | Sécurité → **Journal** | Lignes « Collège : formules de calcul activées / modifiées / retirées (modèle GESCO) » |
| R20 | **Téléphone** : ouvrir l'écran, écrire une formule avec le clavier tactile | Aucun texte coupé ; l'écran défile ; les signes `;` `(` `*` sont accessibles au clavier, sinon les **boutons d'aide** les insèrent (**noter ce qui manque**) |

## Si quelque chose ne va pas

Envoyez-moi : le numéro de la ligne, ce que vous attendiez, ce que vous voyez, et
si possible une capture d'écran. Pour une erreur au démarrage, le texte de
l'écran d'erreur suffit.
