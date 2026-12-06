/// Formules de calcul d'un cycle : une formule par période (semestre, trimestre,
/// composition) et une pour l'année.
///
/// Elles sont enregistrées avec le calendrier du cycle, donc **par année
/// scolaire** : modifier une formule ne change jamais les résultats des années
/// passées. Sans formules enregistrées, le cycle suit le modèle GESCO intégré
/// (voir `moteur_resultats.dart`).
///
/// Variables d'une formule de période : les mois de la période (`octobre`,
/// `novembre`, `décembre`, `janvier`, `février`, `mars`, `avril`, `mai`, `juin`),
/// qui valent la moyenne de l'élève ce mois-là, et `compo`, le mois de
/// composition de la période (janvier au semestre 1, juin au semestre 2).
/// Variables de la formule de l'année : les périodes `P1`, `P2`... (ou `S1`,
/// `T1`, `C1` : la lettre n'a pas d'importance).
library;

import 'arrondi.dart';
import 'formule.dart';
import 'periodes.dart';

/// Une période telle que les formules la voient.
class PeriodeFormule {
  const PeriodeFormule({
    required this.cle,
    required this.libelle,
    required this.mois,
    this.moisCompo,
    this.poidsCompo = 2,
  });

  final String cle;
  final String libelle;
  final List<int> mois;
  final int? moisCompo;
  final int poidsCompo;
}

/// Nom d'un mois dans une formule : 10 -> « octobre », 12 -> « décembre ».
String nomVariableMois(int mois) => libelleMois(mois).toLowerCase();

/// Mois désigné par un nom de variable (minuscules, sans accent).
final Map<String, int> _moisParNom = {
  for (final m in moisScolaires) normaliserNom(libelleMois(m)): m,
  'oct': 10,
  'nov': 11,
  'dec': 12,
  'jan': 1,
  'fev': 2,
  'avr': 4,
};

/// Un modèle de formules proposé comme point de départ.
class ModeleFormules {
  const ModeleFormules(this.cle, this.nom, this.description);

  final String cle;
  final String nom;
  final String description;
}

class FormulesCalcul {
  FormulesCalcul({
    required Map<String, String> periodes,
    required this.annee,
    this.modele = '',
  }) : periodes = Map<String, String>.unmodifiable(periodes);

  /// Texte de la formule de chaque période, par clé de période (t1, t2...).
  final Map<String, String> periodes;

  /// Texte de la formule de l'année.
  final String annee;

  /// Nom du modèle de départ (« Semestre avec composition : formule A »), vide
  /// pour une formule écrite librement. C'est une indication : les formules
  /// enregistrées sont celles de [periodes] et [annee], même modifiées.
  final String modele;

  final Map<String, Intervalle?> _memoireBornes = {};

  static const String avertissementEchelle =
      'La formule de calcul de ce cycle peut donner des moyennes supérieures à '
      '20. Elles ne sont pas tronquées, et aucune mention, décision, seuil '
      'd\'admission ni couleur ne leur est appliqué.';

  // ------------------------------------------------------------- Variables

  static int? _moisDeVariable(String nom, PeriodeFormule p) =>
      nom == 'compo' ? p.moisCompo : _moisParNom[nom];

  /// Numéro (à partir de 1) de la période désignée par [nom] (« p1 », « s2 »,
  /// « t3 », « c1 »), ou null.
  static int? numeroPeriode(String nom) {
    final m = RegExp(r'^[pstc](\d{1,2})$').firstMatch(nom);
    return m == null ? null : int.parse(m.group(1)!);
  }

  // ---------------------------------------------------------------- Calcul

  /// Moyenne de la période [p] (centièmes), ou null. [moyenneDuMois] donne la
  /// moyenne de l'élève (ou la note de la matière) pour un mois.
  int? evaluerPeriode(PeriodeFormule p, int? Function(int mois) moyenneDuMois) {
    final texte = periodes[p.cle];
    return texte == null ? null : calculerPeriode(texte, p, moyenneDuMois);
  }

  /// Moyenne de l'année (centièmes), ou null. [valeursPeriodes] : la moyenne de
  /// chaque période, dans l'ordre.
  int? evaluerAnnee(List<int?> valeursPeriodes) =>
      calculerAnnee(annee, valeursPeriodes);

  /// Calcule le texte d'une formule de période. Null si le texte est invalide,
  /// si une note utilisée manque, si le calcul est impossible (division par
  /// zéro) ou si le résultat est négatif.
  static int? calculerPeriode(
    String texte,
    PeriodeFormule p,
    int? Function(int mois) moyenneDuMois,
  ) {
    final formule = Formule.essayer(texte);
    if (formule == null) return null;
    final connues = <int, int?>{};
    Fraction? valeur(String nom) {
      final mois = _moisDeVariable(nom, p);
      if (mois == null || !p.mois.contains(mois)) return null;
      if (!connues.containsKey(mois)) connues[mois] = moyenneDuMois(mois);
      final centiemes = connues[mois];
      return centiemes == null ? null : Fraction(centiemes, 100);
    }

    return _versCentiemes(formule, valeur);
  }

  /// Calcule le texte de la formule de l'année.
  static int? calculerAnnee(String texte, List<int?> valeursPeriodes) {
    final formule = Formule.essayer(texte);
    if (formule == null) return null;
    Fraction? valeur(String nom) {
      final n = numeroPeriode(nom);
      if (n == null || n < 1 || n > valeursPeriodes.length) return null;
      final centiemes = valeursPeriodes[n - 1];
      return centiemes == null ? null : Fraction(centiemes, 100);
    }

    return _versCentiemes(formule, valeur);
  }

  static int? _versCentiemes(Formule formule, Fraction? Function(String nom) valeur) {
    try {
      final resultat = formule.evaluer(valeur);
      if (resultat == null) return null;
      final centiemes = (resultat * Fraction(100)).arrondiAuEntier();
      return centiemes < 0 ? null : centiemes;
    } on ErreurFormule {
      return null;
    }
  }

  /// Mois dont la moyenne entre dans la formule de [p] (tous les mois de la
  /// période si la formule est illisible).
  Set<int> moisUtilises(PeriodeFormule p) {
    final texte = periodes[p.cle];
    final formule = texte == null ? null : Formule.essayer(texte);
    if (formule == null) return {...p.mois};
    final mois = <int>{};
    for (final nom in formule.variables) {
      final m = _moisDeVariable(nom, p);
      if (m != null && p.mois.contains(m)) mois.add(m);
    }
    return mois;
  }

  /// Positions (à partir de 0) des périodes que la formule de l'année utilise
  /// (toutes si elle est illisible).
  Set<int> periodesUtilisees(int nombrePeriodes) {
    final formule = Formule.essayer(annee);
    if (formule == null) return {for (var i = 0; i < nombrePeriodes; i++) i};
    final positions = <int>{};
    for (final nom in formule.variables) {
      final n = numeroPeriode(nom);
      if (n != null && n >= 1 && n <= nombrePeriodes) positions.add(n - 1);
    }
    return positions;
  }

  // ---------------------------------------------------------------- Bornes

  /// Plus petite et plus grande moyenne que donne la formule de [p] quand les
  /// moyennes mensuelles vont de 0 à 20. Null si la formule est illisible ou ne
  /// se calcule jamais.
  Intervalle? bornesPeriode(PeriodeFormule p) {
    final texte = periodes[p.cle];
    if (texte == null) return null;
    final cle = '${p.cle}|${p.moisCompo}|${p.mois.join(',')}|$texte';
    if (_memoireBornes.containsKey(cle)) return _memoireBornes[cle];
    final resultat = _bornesPeriodeTexte(texte, p);
    _memoireBornes[cle] = resultat;
    return resultat;
  }

  static Intervalle? _bornesPeriodeTexte(String texte, PeriodeFormule p) {
    final formule = Formule.essayer(texte);
    if (formule == null) return null;
    final intervalles = <String, Intervalle>{
      for (final m in p.mois) 'm$m': Intervalle(Fraction(0), Fraction(20)),
    };
    return formule.bornes(
      cleDe: (nom) {
        final m = _moisDeVariable(nom, p);
        return m == null ? null : 'm$m';
      },
      intervalles: intervalles,
    );
  }

  /// Plus petite et plus grande moyenne annuelle possibles.
  Intervalle? bornesAnnee(List<PeriodeFormule> structure) {
    final description = [
      for (final p in structure) '${p.cle}:${periodes[p.cle]}',
    ].join('/');
    final cle = 'annee|$annee|$description';
    if (_memoireBornes.containsKey(cle)) return _memoireBornes[cle];
    final formule = Formule.essayer(annee);
    Intervalle? resultat;
    if (formule != null) {
      final intervalles = <String, Intervalle>{};
      for (var i = 0; i < structure.length; i++) {
        intervalles['p${i + 1}'] = bornesPeriode(structure[i]) ??
            Intervalle(Fraction(0), Fraction(20));
      }
      resultat = formule.bornes(
        cleDe: (nom) {
          final n = numeroPeriode(nom);
          return n == null ? null : 'p$n';
        },
        intervalles: intervalles,
      );
    }
    _memoireBornes[cle] = resultat;
    return resultat;
  }

  static bool _depasseVingt(Intervalle? b) =>
      b != null && b.max.compareTo(Fraction(20)) > 0;

  /// Vrai si la formule de [p] peut donner plus de 20.
  bool periodePeutDepasserVingt(PeriodeFormule p) => _depasseVingt(bornesPeriode(p));

  /// Vrai si la moyenne annuelle peut dépasser 20.
  bool anneePeutDepasserVingt(List<PeriodeFormule> structure) =>
      _depasseVingt(bornesAnnee(structure));

  // ------------------------------------------------------------ Validation

  /// Problèmes de ces formules pour la structure [structure] (liste vide si
  /// tout est correct). Toute formule doit être valide pour être activée.
  List<String> erreurs(List<PeriodeFormule> structure) {
    final e = <String>[];
    for (final p in structure) {
      e.addAll(erreursPeriode(p));
    }
    for (final cle in periodes.keys) {
      if (!structure.any((p) => p.cle == cle)) {
        e.add(
          'Formule enregistrée pour « $cle », qui n\'est pas une période de ce '
          'calendrier.',
        );
      }
    }
    e.addAll(erreursAnnee(structure));
    return e;
  }

  /// Problèmes de la formule de la période [p] (liste vide si elle est correcte).
  List<String> erreursPeriode(PeriodeFormule p) {
    final texte = periodes[p.cle];
    if (texte == null || texte.trim().isEmpty) {
      return ['Formule de « ${p.libelle} » : elle est vide.'];
    }
    return _erreursPeriode(texte, p);
  }

  List<String> _erreursPeriode(String texte, PeriodeFormule p) {
    final nom = '« ${p.libelle} »';
    Formule? formule;
    String? probleme;
    try {
      formule = Formule.analyser(texte);
    } on ErreurFormule catch (erreur) {
      probleme = erreur.toString();
    }
    if (formule == null) return ['Formule de $nom : $probleme'];

    final noms = formule.variables;
    if (noms.isEmpty) {
      return [
        'Formule de $nom : elle n\'utilise aucune note. Écrivez par exemple '
        '${nomVariableMois(p.mois.isEmpty ? 10 : p.mois.first)}.',
      ];
    }
    final mois = [
      for (final m in moisScolaires)
        if (p.mois.contains(m)) nomVariableMois(m),
    ].join(', ');
    final e = <String>[];
    final tries = noms.toList()..sort();
    for (final v in tries) {
      if (v == 'compo') {
        if (p.moisCompo == null) {
          e.add(
            'Formule de $nom : « compo » n\'existe pas, cette période n\'a pas de '
            'mois de composition. Écrivez le nom du mois.',
          );
        }
        continue;
      }
      final m = _moisParNom[v];
      if (m == null) {
        e.add('Formule de $nom : « $v » n\'est pas un mois. Mois de cette période : $mois.');
      } else if (!p.mois.contains(m)) {
        e.add(
          'Formule de $nom : « $v » n\'appartient pas à cette période. Mois de '
          'cette période : $mois.',
        );
      }
    }
    if (e.isNotEmpty) return e;

    final b = bornesPeriode(p);
    if (b == null) {
      return ['Formule de $nom : le calcul est impossible (division par zéro ?).'];
    }
    if (b.min.compareTo(Fraction(0)) < 0) {
      return [
        'Formule de $nom : elle peut donner une moyenne négative (jusqu\'à '
        '${_points(b.min)}).',
      ];
    }
    return <String>[];
  }

  /// Problèmes de la formule de l'année (liste vide si elle est correcte).
  List<String> erreursAnnee(List<PeriodeFormule> structure) {
    const debut = 'Formule de l\'année';
    if (annee.trim().isEmpty) return ['$debut : elle est vide.'];
    Formule? formule;
    String? probleme;
    try {
      formule = Formule.analyser(annee);
    } on ErreurFormule catch (erreur) {
      probleme = erreur.toString();
    }
    if (formule == null) return ['$debut : $probleme'];

    final noms = formule.variables;
    if (noms.isEmpty) {
      return ['$debut : elle n\'utilise aucune période. Écrivez par exemple P1.'];
    }
    final e = <String>[];
    final tries = noms.toList()..sort();
    final plage = structure.length > 1 ? 'P1 à P${structure.length}' : 'P1';
    for (final v in tries) {
      final n = numeroPeriode(v);
      if (n == null || n < 1 || n > structure.length) {
        e.add(
          '$debut : « $v » n\'est pas une période de ce cycle. Écrivez $plage '
          '(ou S1, T1, C1 : la lettre n\'a pas d\'importance).',
        );
      }
    }
    if (e.isNotEmpty) return e;

    final b = bornesAnnee(structure);
    if (b == null) {
      return ['$debut : le calcul est impossible (division par zéro ?).'];
    }
    if (b.min.compareTo(Fraction(0)) < 0) {
      return [
        '$debut : elle peut donner une moyenne négative (jusqu\'à ${_points(b.min)}).',
      ];
    }
    return <String>[];
  }

  /// « 12,50 » pour 25/2 (points sur 20, arrondis au centième).
  static String _points(Fraction f) =>
      formaterCentiemes((f * Fraction(100)).arrondiAuEntier());

  // ---------------------------------------------------------------- Modèles

  /// Modèles utilisables avec cette structure : la moyenne simple des mois
  /// toujours ; les formules A, B et C des semestres quand chaque période a un
  /// mois de composition et au moins un autre mois.
  static List<ModeleFormules> modelesPour(List<PeriodeFormule> structure) {
    final liste = <ModeleFormules>[
      const ModeleFormules(
        'moyenne_mois',
        'Moyenne des mois',
        'Chaque période est la moyenne de ses mois (ou la moyenne du mois pour une '
            'composition seule) ; l\'année est la moyenne des périodes. Une note '
            'manquante est ignorée.',
      ),
    ];
    if (_toutesAvecCompo(structure)) {
      liste.addAll(const [
        ModeleFormules(
          'formule_a',
          'Semestre avec composition : formule A',
          '(poids × composition + moyenne des autres mois arrondie) ÷ (poids + 1). '
              'La moyenne reste sur 20. Année = moyenne des périodes.',
        ),
        ModeleFormules(
          'formule_b',
          'Semestre avec composition : formule B',
          '(poids × composition + somme des autres mois) ÷ (poids + nombre des '
              'autres mois). La moyenne reste sur 20.',
        ),
        ModeleFormules(
          'formule_c',
          'Semestre avec composition : formule C',
          '(poids × composition + somme des autres mois) ÷ (poids + 1). La moyenne '
              'peut dépasser 20.',
        ),
      ]);
    }
    return liste;
  }

  static bool _toutesAvecCompo(List<PeriodeFormule> structure) =>
      structure.isNotEmpty &&
      structure.every(
        (p) =>
            p.moisCompo != null &&
            p.mois.contains(p.moisCompo) &&
            p.mois.length > 1,
      );

  static List<int> _dansLOrdre(Iterable<int> mois) => [
        for (final m in moisScolaires)
          if (mois.contains(m)) m,
      ];

  /// Formules d'un modèle pour [structure]. [prefixe] : la lettre des périodes
  /// dans la formule de l'année (S pour des semestres, T, C ou P). Null si le
  /// modèle n'existe pas ou ne convient pas à cette structure.
  static FormulesCalcul? depuisModele(
    String cle,
    List<PeriodeFormule> structure, {
    String prefixe = 'P',
  }) {
    final modele = modelesPour(structure).where((m) => m.cle == cle);
    if (modele.isEmpty) return null;
    final nomModele = modele.first.nom;
    final textes = <String, String>{};
    for (final p in structure) {
      final mois = _dansLOrdre(p.mois);
      if (cle == 'moyenne_mois') {
        textes[p.cle] = mois.length == 1
            ? nomVariableMois(mois.first)
            : 'moy(${mois.map(nomVariableMois).join('; ')})';
        continue;
      }
      final compo = p.moisCompo!;
      final autres = [for (final m in mois) if (m != compo) m];
      final w = p.poidsCompo;
      final somme = autres.map(nomVariableMois).join(' + ');
      final liste = autres.map(nomVariableMois).join('; ');
      final nomCompo = nomVariableMois(compo);
      final diviseurA = w + 1;
      final diviseurB = w + autres.length;
      textes[p.cle] = switch (cle) {
        'formule_a' => '($w * $nomCompo + arrondi(moy($liste))) / $diviseurA',
        'formule_b' => '($w * $nomCompo + $somme) / $diviseurB',
        _ => '($w * $nomCompo + $somme) / $diviseurA',
      };
    }
    final n = structure.length;
    final noms = [for (var i = 1; i <= n; i++) '$prefixe$i'];
    final String anneeTexte;
    if (n == 1) {
      anneeTexte = noms.first;
    } else if (cle == 'moyenne_mois') {
      anneeTexte = 'moy(${noms.join('; ')})';
    } else {
      anneeTexte = '(${noms.join(' + ')}) / $n';
    }
    return FormulesCalcul(periodes: textes, annee: anneeTexte, modele: nomModele);
  }

  // ------------------------------------------------------- Enregistrement

  FormulesCalcul copyWith({
    Map<String, String>? periodes,
    String? annee,
    String? modele,
  }) =>
      FormulesCalcul(
        periodes: periodes ?? this.periodes,
        annee: annee ?? this.annee,
        modele: modele ?? this.modele,
      );

  Map<String, Object?> toJson() => {
        if (modele.isNotEmpty) 'modele': modele,
        'periodes': periodes,
        'annee': annee,
      };

  /// Relit des formules enregistrées ; [FormatException] si le contenu est
  /// illisible.
  factory FormulesCalcul.fromJson(Map<String, dynamic> json) {
    final brutes = json['periodes'];
    if (brutes is! Map) throw const FormatException('Formules sans périodes.');
    final textes = <String, String>{};
    for (final entree in brutes.entries) {
      final valeur = entree.value;
      if (entree.key is! String || valeur is! String) {
        throw const FormatException('Formule de période illisible.');
      }
      textes[entree.key as String] = valeur;
    }
    final anneeTexte = json['annee'];
    if (anneeTexte is! String) {
      throw const FormatException('Formule de l\'année illisible.');
    }
    return FormulesCalcul(
      periodes: textes,
      annee: anneeTexte,
      modele: json['modele'] as String? ?? '',
    );
  }

  @override
  bool operator ==(Object other) {
    if (other is! FormulesCalcul) return false;
    if (other.annee != annee || other.modele != modele) return false;
    if (other.periodes.length != periodes.length) return false;
    for (final entree in periodes.entries) {
      if (other.periodes[entree.key] != entree.value) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
        annee,
        modele,
        Object.hashAllUnordered(
          [for (final e in periodes.entries) Object.hash(e.key, e.value)],
        ),
      );
}
