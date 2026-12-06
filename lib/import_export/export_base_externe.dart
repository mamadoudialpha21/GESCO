/// Échange de données avec une autre base de données.
///
/// Un « paquet » est un ensemble de tables à plat (une ligne = un fait) dont les
/// noms de colonnes sont stables. Il s'écrit en classeur Excel (une feuille par
/// table, plus une feuille « LISEZ-MOI ») et en JSON, avec exactement les mêmes
/// lignes. Rien n'est lu dans la base ici : tout se teste sans fichier.
///
/// Les moyennes, rangs, mentions et décisions sont ceux que GESCO calcule avec
/// la méthode de chaque cycle (voir la table `methodes_calcul`) : la base qui
/// reçoit le fichier n'a pas à les recalculer.
library;

import 'dart:convert';

import '../app/calcul_classe.dart';
import '../data/modeles_donnees.dart';
import '../domain/calendrier.dart';
import '../domain/modeles.dart';
import '../domain/periodes.dart';
import '../tableur/classeur.dart';
import 'modele_export.dart';

/// Identifiant du format, écrit en tête du fichier JSON.
const String identifiantFormatEchange = 'gesco-echange';

/// Version du format. Elle augmente quand une colonne change de sens ou
/// disparaît ; ajouter une colonne à la fin d'une table ne change pas la version.
const int versionFormatEchange = 1;

/// Nom de la feuille d'explications du classeur (la seule qui n'est pas une table).
const String feuilleLisezMoi = 'LISEZ-MOI';

/// Consignes de lecture, écrites dans le JSON et dans la feuille LISEZ-MOI.
const List<String> notesDeLectureEchange = [
  'Chaque table est un tableau à plat : une ligne = un fait. Les noms de colonnes '
      'sont stables (voir version_format).',
  'Les identifiants (colonnes se terminant par _id) sont propres à la base GESCO '
      'd\'origine. D\'un établissement à l\'autre, un élève se reconnaît à son matricule.',
  'Les notes et les moyennes sont sur 20, avec deux décimales. Une case vide veut '
      'dire : pas de note ou pas de moyenne (jamais zéro).',
  'La table notes ne contient que les cases saisies (note, absent ou dispensé). '
      'Une matière sans ligne pour un mois n\'a pas été saisie. Un élève absent ou '
      'dispensé n\'a pas de zéro : la matière est exclue de sa moyenne.',
  'Les mois sont numérotés de 1 à 12 (octobre = 10, janvier = 1, juin = 6). '
      'Les dates sont au format AAAA-MM-JJ. Les cases oui/non valent 1 ou 0.',
  'Une étendue (colonne etendue) est un mois (m10, m11...), une période (t1, s1, '
      'c1...) ou l\'année entière (annee). Les rangs tiennent compte des ex æquo '
      '(1, 1, 3) et ne concernent que les élèves inscrits.',
  'Les moyennes viennent de la méthode de calcul de chaque cycle, décrite dans les '
      'tables methodes_calcul et periodes.',
];

/// Une colonne d'une table, avec son explication.
class ColonneEchange {
  const ColonneEchange(this.nom, this.description);

  final String nom;
  final String description;
}

/// Une table à plat : colonnes et lignes (texte, entier, décimal ou null).
class TableEchange {
  const TableEchange({
    required this.nom,
    required this.description,
    required this.colonnes,
    required this.lignes,
  });

  /// Nom de la table, de la feuille et de la clé JSON (minuscules, sans accent).
  final String nom;
  final String description;
  final List<ColonneEchange> colonnes;

  /// Chaque ligne a autant de valeurs que de colonnes.
  final List<List<Object?>> lignes;

  int get nbLignes => lignes.length;

  /// Les lignes sous forme d'objets {colonne: valeur}, pour le JSON.
  List<Map<String, Object?>> get enregistrements => [
        for (final ligne in lignes)
          {
            for (var i = 0; i < colonnes.length; i++) colonnes[i].nom: ligne[i],
          },
      ];
}

/// L'ensemble des tables exportées et le contexte (établissement, année, date).
class PaquetEchange {
  const PaquetEchange({required this.contexte, required this.tables});

  final ContexteExport contexte;
  final List<TableEchange> tables;

  /// La table de ce nom ; lève une erreur si elle n'existe pas.
  TableEchange table(String nom) => tables.firstWhere((t) => t.nom == nom);

  /// Nombre de lignes de chaque table, dans l'ordre.
  Map<String, int> get lignesParTable => {for (final t in tables) t.nom: t.nbLignes};

  /// Contenu du fichier JSON.
  Map<String, Object?> enJson() => {
        'format': identifiantFormatEchange,
        'version_format': versionFormatEchange,
        'application': 'GESCO',
        'genere_le': contexte.date.toIso8601String(),
        'etablissement': contexte.etablissement,
        'annee_scolaire': contexte.annee,
        'notes_de_lecture': notesDeLectureEchange,
        'tables': {
          for (final t in tables)
            t.nom: {
              'description': t.description,
              'colonnes': [
                for (final c in t.colonnes) {'nom': c.nom, 'description': c.description},
              ],
              'lignes': t.enregistrements,
            },
        },
      };

  /// Texte du fichier JSON (indenté, lisible).
  String texteJson() => const JsonEncoder.withIndent('  ').convert(enJson());

  /// Feuilles du classeur : LISEZ-MOI d'abord, puis une feuille par table.
  List<FeuilleEcrite> versFeuilles() => [
        _feuilleLisezMoi(),
        for (final t in tables) _feuilleTable(t),
      ];

  FeuilleEcrite _feuilleLisezMoi() {
    CelluleEcrite t(String s, [StyleCellule style = StyleCellule.normal]) =>
        CelluleEcrite(s, style);
    final lignes = <List<CelluleEcrite?>>[
      [t('Échange de données GESCO', StyleCellule.titre)],
      [
        t(
          [
            if (contexte.etablissement.isNotEmpty) contexte.etablissement,
            if (contexte.annee.isNotEmpty) 'Année scolaire ${contexte.annee}',
            'Édité le ${dateFr(contexte.date)}',
            'Format $identifiantFormatEchange, version $versionFormatEchange',
          ].join('  ·  '),
          StyleCellule.discret,
        ),
      ],
      <CelluleEcrite?>[],
      [
        t(
          'Chaque autre feuille de ce classeur est une table : la première ligne '
          'donne les noms des colonnes, les lignes suivantes les données.',
          StyleCellule.discret,
        ),
      ],
      for (final note in notesDeLectureEchange) [t('• $note', StyleCellule.discret)],
    ];
    for (final table in tables) {
      lignes.add(<CelluleEcrite?>[]);
      lignes.add([
        t(table.nom, StyleCellule.etiquette),
        t('${table.description} (${table.nbLignes} ligne${table.nbLignes > 1 ? 's' : ''})'),
      ]);
      lignes.add([t('colonne', StyleCellule.entete), t('contenu', StyleCellule.entete)]);
      for (final c in table.colonnes) {
        lignes.add([t(c.nom), t(c.description)]);
      }
    }
    return FeuilleEcrite(feuilleLisezMoi, lignes, largeurs: const [26, 100]);
  }

  FeuilleEcrite _feuilleTable(TableEchange table) {
    final lignes = <List<CelluleEcrite?>>[
      [for (final c in table.colonnes) CelluleEcrite(c.nom, StyleCellule.entete)],
      for (final ligne in table.lignes)
        [
          for (final v in ligne)
            v == null
                ? null
                : CelluleEcrite(v, v is double ? StyleCellule.note : StyleCellule.normal),
        ],
    ];
    final largeurs = <double>[];
    for (var i = 0; i < table.colonnes.length; i++) {
      var plus = table.colonnes[i].nom.length;
      for (final ligne in table.lignes.take(200)) {
        final v = ligne[i];
        if (v != null && v.toString().length > plus) plus = v.toString().length;
      }
      largeurs.add((plus + 2).clamp(8, 40).toDouble());
    }
    return FeuilleEcrite(table.nom, lignes, largeurs: largeurs);
  }
}

// ------------------------------------------------------------------ Construction

/// Une étendue de calcul d'une classe : mois, période, séquence ou année.
class _Etendue {
  const _Etendue(this.cle, this.type, this.libelle, this.portee);

  final String cle;
  final String type;
  final String libelle;
  final Portee portee;
}

List<_Etendue> _etendues(Calendrier c) => [
      for (final m in c.moisDeSaisie) _Etendue('m$m', 'mois', c.libelleDuMois(m), Portee.mois(m)),
      for (final p in c.periodes) _Etendue(p.cle, 'periode', p.libelle, Portee.periode(p)),
      for (final s in c.sequences) _Etendue(s.cle, 'sequence', s.libelle, Portee.periode(s)),
      _Etendue(cleAnnee, 'annee', 'Année entière', const Portee.annee()),
    ];

String _cleCycle(CalculClasse c) => c.classe.classe.cycle?.cle ?? 'non_defini';

String _cleMethode(MethodeCalcul m) => switch (m) {
      MethodeCalcul.compositions => 'compositions',
      MethodeCalcul.semestresCompo => 'semestres_compo',
      MethodeCalcul.moyenneDesMois => 'moyenne_des_mois',
    };

String _formuleMethode(Calendrier c, FormuleSemestre formule) {
  final formules = c.formules;
  if (formules == null) return _formuleModeleGesco(c, formule);
  // Formules écrites par l'administrateur : elles remplacent le modèle GESCO.
  final lignes = <String>[];
  for (final p in c.periodes) {
    final texte = formules.periodes[p.cle] ?? '';
    lignes.add('${p.libelle} = $texte');
  }
  final periodes = lignes.join(' ; ');
  final depart = formules.modele.isEmpty
      ? ''
      : ' (point de départ : ${formules.modele})';
  return 'Formules de l\'administrateur$depart. Moyenne d\'un mois = somme des '
      'notes ÷ nombre de matières. $periodes ; année = ${formules.annee}.';
}

String _formuleModeleGesco(Calendrier c, FormuleSemestre formule) => switch (c.methode) {
      MethodeCalcul.compositions =>
        'Moyenne d\'une composition = somme des notes de la composition ÷ nombre de '
            'matières. Note finale = somme des moyennes des compositions ÷ nombre de '
            'compositions.',
      MethodeCalcul.semestresCompo =>
        'Moyenne d\'un mois = somme des notes ÷ nombre de matières. Janvier est la '
            'composition 1 et juin la composition 2. Moyenne d\'un semestre = '
            '${_formuleSemestre(formule)} '
            'Moyenne de l\'année = (semestre 1 + semestre 2) ÷ 2.',
      MethodeCalcul.moyenneDesMois =>
        'Moyenne d\'une période = moyenne de ses moyennes mensuelles. Moyenne de '
            'l\'année = moyenne des moyennes des périodes.',
    };

/// La formule du semestre choisie pour l'année (Paramètres > Résultats).
String _formuleSemestre(FormuleSemestre f) => switch (f) {
      FormuleSemestre.a =>
        '(2 × composition + moyenne des autres mois du semestre) ÷ 3 (formule A).',
      FormuleSemestre.b =>
        '(2 × composition + somme des autres mois du semestre) ÷ 5 au semestre 1 '
            'et ÷ 6 au semestre 2 (formule B).',
      FormuleSemestre.c =>
        '(2 × composition + somme des autres mois du semestre) ÷ 3 (formule C : '
            'la moyenne peut dépasser 20 ; elle n\'est pas tronquée).',
    };

int _oui(bool b) => b ? 1 : 0;

double? _sur20(int? centiemes) => centiemes == null ? null : centiemes / 100;

int _comparer(String a, String b) => a.toLowerCase().compareTo(b.toLowerCase());

/// Construit toutes les tables de l'échange.
///
/// [calculs] : les classes chargées avec leurs notes ; [fiches] : les élèves
/// inscrits avec leur fiche. [avecMoyennesMatieres] ajoute la table des notes et
/// rangs par matière (la plus volumineuse).
PaquetEchange construirePaquetEchange({
  required ContexteExport contexte,
  required Etablissement etablissement,
  required List<CalculClasse> calculs,
  required List<(Eleve, EleveInscrit)> fiches,
  bool avecMoyennesMatieres = true,
}) {
  const colEtendue = [
    ColonneEchange('etendue', 'Clé de l\'étendue : m10 (mois), t1 ou s1 ou c1 (période), annee.'),
    ColonneEchange('type_etendue', 'mois, periode, sequence ou annee.'),
    ColonneEchange('libelle_etendue', 'Nom de l\'étendue : « Novembre », « Semestre 1 »...'),
  ];

  // ---- établissement
  final tableEtablissement = TableEchange(
    nom: 'etablissement',
    description: 'L\'établissement et l\'année scolaire (une seule ligne).',
    colonnes: const [
      ColonneEchange('nom', 'Nom de l\'établissement.'),
      ColonneEchange('annee_scolaire', 'Année scolaire exportée (2026-2027).'),
      ColonneEchange('adresse', 'Adresse.'),
      ColonneEchange('telephone', 'Téléphone.'),
      ColonneEchange('email', 'Adresse électronique.'),
      ColonneEchange('directeur', 'Nom du directeur.'),
      ColonneEchange('devise', 'Devise de l\'établissement.'),
    ],
    lignes: [
      [
        etablissement.nom,
        contexte.annee,
        etablissement.adresse,
        etablissement.telephone,
        etablissement.email,
        etablissement.directeur,
        etablissement.devise,
      ],
    ],
  );

  // ---- classes
  final tableClasses = TableEchange(
    nom: 'classes',
    description: 'Les classes de l\'année scolaire.',
    colonnes: const [
      ColonneEchange('classe_id', 'Identifiant de la classe dans la base d\'origine.'),
      ColonneEchange('nom', 'Nom de la classe (7e A, Tle SM...).'),
      ColonneEchange('niveau_code', 'Code du niveau : 1 à 13 (13 = terminale), 14 à 16 maternelle.'),
      ColonneEchange('niveau', 'Nom du niveau.'),
      ColonneEchange('cycle', 'maternelle, primaire, college ou lycee.'),
      ColonneEchange('option', 'Option du lycée : SM, SE ou SS ; vide ailleurs.'),
      ColonneEchange('effectif_inscrits', 'Nombre d\'élèves actuellement inscrits.'),
      ColonneEchange('effectif_total', 'Nombre d\'élèves de la classe, partis et abandons compris.'),
      ColonneEchange('capacite', 'Capacité d\'accueil ; vide si non limitée.'),
      ColonneEchange('professeur_principal', 'Nom du professeur principal.'),
    ],
    lignes: [
      for (final c in calculs)
        [
          c.classe.classe.id,
          c.classe.classe.nom,
          c.classe.classe.niveauCode,
          c.classe.classe.libelleNiveau,
          c.classe.classe.cycle?.cle ?? '',
          c.classe.classe.serie?.code ?? '',
          c.classe.nbActifs,
          c.classe.nbEleves,
          c.classe.classe.capacite,
          c.classe.profPrincipalNom,
        ],
    ],
  );

  // ---- matières
  final tableMatieres = TableEchange(
    nom: 'matieres',
    description: 'Les matières de chaque classe, avec leur coefficient.',
    colonnes: const [
      ColonneEchange('matiere_id', 'Identifiant de la matière dans la base d\'origine.'),
      ColonneEchange('classe_id', 'Classe de la matière (table classes).'),
      ColonneEchange('classe', 'Nom de la classe.'),
      ColonneEchange('ordre', 'Position de la matière dans les bulletins.'),
      ColonneEchange('nom', 'Nom de la matière.'),
      ColonneEchange('coefficient', 'Coefficient (1, 1.5, 2...).'),
      ColonneEchange('bareme', 'Barème des notes de la matière (20 par défaut).'),
      ColonneEchange('facultative', '1 si la matière est facultative, sinon 0.'),
    ],
    lignes: [
      for (final c in calculs)
        for (final m in c.matieres)
          [
            m.id,
            c.classe.classe.id,
            c.classe.classe.nom,
            m.ordre,
            m.nom,
            m.coefficient / 100,
            m.bareme,
            _oui(m.facultative),
          ],
    ],
  );

  // ---- élèves
  final tries = [...fiches]..sort((a, b) {
      final c = _comparer(a.$2.classeNom, b.$2.classeNom);
      if (c != 0) return c;
      final n = _comparer(a.$1.nom, b.$1.nom);
      if (n != 0) return n;
      final p = _comparer(a.$1.prenom, b.$1.prenom);
      return p != 0 ? p : a.$2.inscriptionId.compareTo(b.$2.inscriptionId);
    });
  final tableEleves = TableEchange(
    nom: 'eleves',
    description: 'Les élèves inscrits dans l\'année, avec leur fiche.',
    colonnes: const [
      ColonneEchange('inscription_id', 'Inscription de l\'élève cette année (identifiant local).'),
      ColonneEchange('eleve_id', 'Élève (identifiant local, le même d\'une année à l\'autre).'),
      ColonneEchange('matricule', 'Matricule : clé qui identifie l\'élève d\'un établissement à l\'autre.'),
      ColonneEchange('nom', 'Nom de famille.'),
      ColonneEchange('prenom', 'Prénom(s).'),
      ColonneEchange('sexe', 'M ou F.'),
      ColonneEchange('date_naissance', 'Date de naissance (AAAA-MM-JJ), vide si inconnue.'),
      ColonneEchange('lieu_naissance', 'Lieu de naissance.'),
      ColonneEchange('classe_id', 'Classe de l\'élève (table classes).'),
      ColonneEchange('classe', 'Nom de la classe.'),
      ColonneEchange('statut', 'inscrit, depart ou abandon.'),
      ColonneEchange('nom_pere', 'Nom du père.'),
      ColonneEchange('nom_mere', 'Nom de la mère.'),
      ColonneEchange('contact_parent', 'Téléphone des parents.'),
      ColonneEchange('adresse', 'Adresse de la famille.'),
      ColonneEchange('telephone', 'Téléphone de l\'élève.'),
      ColonneEchange('nom_tuteur', 'Nom du tuteur.'),
      ColonneEchange('contact_tuteur', 'Téléphone du tuteur.'),
    ],
    lignes: [
      for (final (e, i) in tries)
        [
          i.inscriptionId,
          e.id,
          e.matricule,
          e.nom,
          e.prenom,
          e.sexe,
          e.dateNaissance ?? '',
          e.lieuNaissance,
          i.classeId,
          i.classeNom,
          i.statut.cle,
          e.nomPere,
          e.nomMere,
          e.contactParent,
          e.adresse,
          e.telephone,
          e.nomTuteur,
          e.contactTuteur,
        ],
    ],
  );

  // ---- notes (une ligne par case saisie)
  final lignesNotes = <List<Object?>>[];
  for (final c in calculs) {
    for (var k = 0; k < c.eleves.length; k++) {
      final e = c.eleves[k];
      final d = c.donnees[k];
      for (final m in c.matieres) {
        for (final mois in moisScolaires) {
          final s = d.saisie(m.id, mois);
          if (s == null) continue;
          lignesNotes.add([
            e.inscriptionId,
            e.matricule,
            c.classe.classe.id,
            m.id,
            m.nom,
            mois,
            libelleMois(mois),
            s.etat.name,
            _sur20(s.centiemes),
            s.brut == null ? null : s.brut! / 100,
            s.bareme,
          ]);
        }
      }
    }
  }
  final tableNotes = TableEchange(
    nom: 'notes',
    description: 'Les notes saisies : une ligne par élève, matière et mois.',
    colonnes: const [
      ColonneEchange('inscription_id', 'Inscription de l\'élève (table eleves).'),
      ColonneEchange('matricule', 'Matricule de l\'élève.'),
      ColonneEchange('classe_id', 'Classe (table classes).'),
      ColonneEchange('matiere_id', 'Matière (table matieres).'),
      ColonneEchange('matiere', 'Nom de la matière.'),
      ColonneEchange('mois', 'Numéro du mois : 10, 11, 12, 1, 2, 3, 4, 5 ou 6.'),
      ColonneEchange('libelle_mois', 'Nom du mois.'),
      ColonneEchange('etat', 'saisie (une note), absent ou dispense.'),
      ColonneEchange('note_sur_20', 'Note ramenée sur 20 ; vide si absent ou dispensé.'),
      ColonneEchange('note_saisie', 'Note telle qu\'elle a été saisie, si le barème n\'était pas 20.'),
      ColonneEchange('bareme_saisie', 'Barème de la saisie d\'origine, si ce n\'était pas 20.'),
    ],
    lignes: lignesNotes,
  );

  // ---- moyennes générales
  final lignesMoyennes = <List<Object?>>[];
  for (final c in calculs) {
    final parInscription = {for (final e in c.eleves) e.inscriptionId: e};
    for (final et in _etendues(c.calendrier)) {
      for (final r in c.resultats(et.portee)) {
        final e = parInscription[r.inscriptionId]!;
        lignesMoyennes.add([
          e.inscriptionId,
          e.matricule,
          c.classe.classe.id,
          c.classe.classe.nom,
          et.cle,
          et.type,
          et.libelle,
          _sur20(r.moyenne),
          r.rang,
          r.mention,
          r.decision,
          _oui(r.incomplet),
          e.statut.cle,
        ]);
      }
    }
  }
  final tableMoyennes = TableEchange(
    nom: 'moyennes',
    description: 'La moyenne générale, le rang, la mention et la décision de chaque '
        'élève pour chaque mois, période et pour l\'année.',
    colonnes: [
      const ColonneEchange('inscription_id', 'Inscription de l\'élève (table eleves).'),
      const ColonneEchange('matricule', 'Matricule de l\'élève.'),
      const ColonneEchange('classe_id', 'Classe (table classes).'),
      const ColonneEchange('classe', 'Nom de la classe.'),
      ...colEtendue,
      const ColonneEchange('moyenne', 'Moyenne générale sur 20 ; vide s\'il n\'y a aucune note.'),
      const ColonneEchange('rang', 'Rang dans la classe (ex æquo : 1, 1, 3) ; vide si non classé.'),
      const ColonneEchange('mention', 'Mention (Passable, Bien...) ; vide sans moyenne.'),
      const ColonneEchange('decision', 'Décision (Admis, Redouble...) ; vide hors fin d\'année.'),
      const ColonneEchange('incomplet', '1 s\'il manque des notes : moyenne calculée sur les données disponibles.'),
      const ColonneEchange('statut', 'Statut d\'inscription de l\'élève : inscrit, depart ou abandon.'),
    ],
    lignes: lignesMoyennes,
  );

  // ---- moyennes par matière
  final lignesMatieres = <List<Object?>>[];
  if (avecMoyennesMatieres) {
    for (final c in calculs) {
      final parInscription = {for (final e in c.eleves) e.inscriptionId: e};
      for (final m in c.matieres) {
        for (final et in _etendues(c.calendrier)) {
          for (final r in c.moteur.classementMatiere(m.id, et.portee)) {
            if (r.note == null) continue;
            final e = parInscription[r.inscriptionId]!;
            lignesMatieres.add([
              e.inscriptionId,
              e.matricule,
              c.classe.classe.id,
              m.id,
              m.nom,
              et.cle,
              et.type,
              et.libelle,
              _sur20(r.note),
              r.rang,
            ]);
          }
        }
      }
    }
  }
  final tableMoyennesMatieres = TableEchange(
    nom: 'moyennes_matieres',
    description: avecMoyennesMatieres
        ? 'La note de chaque élève dans chaque matière, pour chaque mois, période et '
            'pour l\'année, avec son rang dans la matière.'
        : 'Non demandée pour cet export (table vide).',
    colonnes: [
      const ColonneEchange('inscription_id', 'Inscription de l\'élève (table eleves).'),
      const ColonneEchange('matricule', 'Matricule de l\'élève.'),
      const ColonneEchange('classe_id', 'Classe (table classes).'),
      const ColonneEchange('matiere_id', 'Matière (table matieres).'),
      const ColonneEchange('matiere', 'Nom de la matière.'),
      ...colEtendue,
      const ColonneEchange('note_sur_20', 'Note ou moyenne de la matière sur 20.'),
      const ColonneEchange('rang_matiere', 'Rang dans la matière ; vide pour un élève parti.'),
    ],
    lignes: lignesMatieres,
  );

  // ---- méthodes de calcul et périodes, une fois par cycle
  final parCycle = <String, Calendrier>{};
  final formuleParCycle = <String, FormuleSemestre>{};
  for (final c in calculs) {
    parCycle.putIfAbsent(_cleCycle(c), () => c.calendrier);
    formuleParCycle.putIfAbsent(_cleCycle(c), () => c.config.formuleSemestre);
  }
  final tableMethodes = TableEchange(
    nom: 'methodes_calcul',
    description: 'La méthode de calcul des moyennes de chaque cycle.',
    colonnes: const [
      ColonneEchange('cycle', 'maternelle, primaire, college ou lycee.'),
      ColonneEchange('methode', 'compositions, semestres_compo ou moyenne_des_mois.'),
      ColonneEchange('description', 'Description courte (3 compositions...).'),
      ColonneEchange('ponderee', '1 si les moyennes sont pondérées par les coefficients, 0 si elles sont simples.'),
      ColonneEchange('formule', 'La formule en toutes lettres.'),
    ],
    lignes: [
      for (final e in parCycle.entries)
        [
          e.key,
          _cleMethode(e.value.methode),
          e.value.descriptionCourte,
          _oui(e.value.ponderee),
          _formuleMethode(e.value, formuleParCycle[e.key] ?? FormuleSemestre.a),
        ],
    ],
  );
  final tablePeriodes = TableEchange(
    nom: 'periodes',
    description: 'Les périodes (compositions, semestres, trimestres) de chaque cycle.',
    colonnes: const [
      ColonneEchange('cycle', 'maternelle, primaire, college ou lycee.'),
      ColonneEchange('etendue', 'Clé de la période (colonne etendue des autres tables).'),
      ColonneEchange('type_etendue', 'periode ou sequence.'),
      ColonneEchange('libelle', 'Nom de la période.'),
      ColonneEchange('mois', 'Mois qui composent la période, séparés par des virgules.'),
      ColonneEchange('mois_composition', 'Mois de la composition dans la période ; vide s\'il n\'y en a pas.'),
      ColonneEchange('poids_composition', 'Poids de la composition dans la moyenne de la période (2 = double).'),
    ],
    lignes: [
      for (final e in parCycle.entries) ...[
        for (final p in e.value.periodes)
          [e.key, p.cle, 'periode', p.libelle, p.mois.join(','), p.moisCompo, p.poidsCompo],
        for (final s in e.value.sequences)
          [e.key, s.cle, 'sequence', s.libelle, s.mois.join(','), s.moisCompo, s.poidsCompo],
      ],
    ],
  );

  return PaquetEchange(
    contexte: contexte,
    tables: [
      tableEtablissement,
      tableClasses,
      tableMatieres,
      tableEleves,
      tableNotes,
      tableMoyennes,
      tableMoyennesMatieres,
      tableMethodes,
      tablePeriodes,
    ],
  );
}
