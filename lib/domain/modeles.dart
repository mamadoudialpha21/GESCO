/// Modèles du moteur de calcul. Dart pur : aucune dépendance à Flutter ni à
/// la base de données, ce qui permet de tester les calculs isolément.
library;

import 'dart:convert';

import 'arrondi.dart';
import 'historique_coefficients.dart';

/// État d'une cellule de note.
///
/// Une cellule jamais renseignée n'a pas de [Saisie] du tout (« non saisie »).
enum EtatNote {
  /// Une note a été saisie.
  saisie,

  /// L'élève était absent : la matière est exclue du calcul (pas de zéro).
  absent,

  /// L'élève est dispensé : la matière est exclue du calcul.
  dispense,
}

/// Contenu d'une cellule de note (élève, matière, mois).
///
/// [centiemes] est toujours la note ramenée sur 20 : c'est elle que les
/// moyennes utilisent. Quand la note a été saisie sur un autre barème
/// (10, 40, 100...), [brut] et [bareme] gardent la saisie d'origine.
class Saisie {
  const Saisie.valeur(int valeur)
      : etat = EtatNote.saisie,
        centiemes = valeur,
        brut = null,
        bareme = null,
        assert(valeur >= 0 && valeur <= 2000);

  /// Note saisie sur [bareme] (en centièmes : 31 sur 40 -> 3100), convertie
  /// sur 20 au centième près, demi vers le haut.
  const Saisie.surBareme(int this.brut, int this.bareme)
      : etat = EtatNote.saisie,
        centiemes = (2 * brut * 20 + bareme) ~/ (2 * bareme),
        assert(bareme >= 1 && bareme <= 1000),
        assert(brut >= 0 && brut <= bareme * 100);

  const Saisie.absent()
      : etat = EtatNote.absent,
        centiemes = null,
        brut = null,
        bareme = null;

  const Saisie.dispense()
      : etat = EtatNote.dispense,
        centiemes = null,
        brut = null,
        bareme = null;

  final EtatNote etat;

  /// Note sur 20 en centièmes (0 à 2000). Null si absent ou dispensé.
  final int? centiemes;

  /// Note d'origine en centièmes sur [bareme], ou null si elle a été saisie
  /// directement sur 20.
  final int? brut;

  /// Barème de la saisie d'origine, ou null (note saisie sur 20).
  final int? bareme;

  /// Vrai si une note chiffrée a été saisie.
  bool get estNumerique => etat == EtatNote.saisie;

  /// Note telle qu'elle a été tapée (sur son barème) : [brut] si elle existe,
  /// sinon la note sur 20.
  int? get centiemesSaisis => brut ?? centiemes;

  @override
  bool operator ==(Object other) =>
      other is Saisie &&
      other.etat == etat &&
      other.centiemes == centiemes &&
      other.brut == brut &&
      other.bareme == bareme;

  @override
  int get hashCode => Object.hash(etat, centiemes, brut, bareme);

  @override
  String toString() => switch (etat) {
        EtatNote.saisie => brut == null
            ? 'Saisie($centiemes)'
            : 'Saisie($brut sur $bareme = $centiemes sur 20)',
        EtatNote.absent => 'Saisie(absent)',
        EtatNote.dispense => 'Saisie(dispensé)',
      };
}

/// Matière d'une classe avec son coefficient (en centièmes : 2,5 -> 250).
///
/// [coefficient] et [facultative] sont la valeur **actuelle** ; [anciennes]
/// donne les valeurs en vigueur avant un changement en cours d'année. Les
/// calculs lisent la valeur du mois concerné ([coefficientAu], [facultativeAu]),
/// jamais la valeur actuelle directement : un mois déjà noté garde le
/// coefficient avec lequel il a été calculé.
class MatiereCoef {
  const MatiereCoef({
    required this.id,
    required this.nom,
    required this.coefficient,
    this.facultative = false,
    this.archivee = false,
    this.anciennes = const [],
  }) : assert(coefficient > 0);

  final int id;
  final String nom;
  final int coefficient;

  /// Matière facultative : ses notes figurent sur les documents mais ne
  /// comptent pas dans les moyennes générales.
  final bool facultative;

  /// Matière archivée (valeur actuelle) : elle n'est plus attendue à partir
  /// d'un mois ; les mois d'avant la gardent (voir [archiveeAu]).
  final bool archivee;

  /// Valeurs en vigueur avant le dernier changement (voir [HistoriqueCoef]).
  final List<VersionCoef> anciennes;

  HistoriqueCoef get historique => HistoriqueCoef(
        coefficient: coefficient,
        facultative: facultative,
        archivee: archivee,
        anciennes: anciennes,
      );

  /// Coefficient (centièmes) en vigueur pour un mois scolaire.
  int coefficientAu(int mois) =>
      anciennes.isEmpty ? coefficient : historique.auMois(mois).coefficient;

  /// Vrai si la matière est facultative pour un mois scolaire.
  bool facultativeAu(int mois) =>
      anciennes.isEmpty ? facultative : historique.auMois(mois).facultative;

  /// Vrai si la matière est archivée pour un mois scolaire : elle n'y est plus
  /// attendue (ni saisie, ni moyenne, ni mois incomplet).
  bool archiveeAu(int mois) =>
      anciennes.isEmpty ? archivee : historique.auMois(mois).archivee;
}

/// Toutes les données d'un élève nécessaires au calcul pour une classe.
class DonneesEleve {
  const DonneesEleve({
    required this.inscriptionId,
    required this.nom,
    required this.prenom,
    required this.sexe,
    required this.saisies,
    this.actif = true,
  });

  final int inscriptionId;
  final String nom;
  final String prenom;

  /// Faux pour un élève parti ou ayant abandonné : il garde ses notes mais
  /// n'est ni classé ni compté dans les statistiques.
  final bool actif;

  /// 'M' ou 'F'.
  final String sexe;

  /// matiereId -> mois -> saisie. Une entrée absente signifie « non saisie ».
  final Map<int, Map<int, Saisie>> saisies;

  Saisie? saisie(int matiereId, int mois) => saisies[matiereId]?[mois];
}

/// Seuil (>= en centièmes) associé à un libellé : une mention ou une décision.
class Palier {
  const Palier(this.seuil, this.libelle);

  final int seuil;
  final String libelle;

  Map<String, Object?> toJson() => {'seuil': seuil, 'libelle': libelle};

  factory Palier.fromJson(Map<String, dynamic> json) =>
      Palier(json['seuil'] as int, json['libelle'] as String);
}

/// Niveau d'un résultat, utilisé pour les codes couleur de l'interface :
/// vert = bon, orange = moyen, rouge = insuffisant.
enum NiveauResultat { insuffisant, moyen, bon }

/// Formule de la moyenne d'un semestre (périodes avec composition du collège et
/// du lycée), au choix pour chaque année scolaire. Avec une composition de poids
/// 2 (réglage par défaut) : semestre 1 = octobre, novembre, décembre + Compo 1 ;
/// semestre 2 = février, mars, avril, mai + Compo 2.
enum FormuleSemestre {
  /// (2 × Compo + moyenne des autres mois) ÷ 3. Reste sur 20. C'est la formule
  /// appliquée par GESCO jusqu'ici.
  a(
    'A',
    'Formule A : moyenne des autres mois',
    '(2 × Compo + moyenne des autres mois) ÷ 3. La moyenne reste sur 20.',
  ),

  /// (2 × Compo + somme des autres mois) ÷ (2 + nombre d'autres mois) : ÷ 5 au
  /// semestre 1 (trois autres mois), ÷ 6 au semestre 2 (quatre). Reste sur 20.
  b(
    'B',
    'Formule B : somme des autres mois',
    '(2 × Compo + somme des autres mois) ÷ 5 au semestre 1 et ÷ 6 au semestre 2. '
        'La moyenne reste sur 20.',
  ),

  /// Formule littérale du cahier des charges : (2 × Compo + somme des autres
  /// mois) ÷ 3. Peut dépasser 20 (jusqu'à 33,33 au semestre 1, 40 au semestre 2).
  c(
    'C',
    'Formule C : formule littérale ÷ 3',
    '(2 × Compo + somme des autres mois) ÷ 3. La moyenne peut dépasser 20 '
        '(jusqu\'à 33,33 au semestre 1 et 40 au semestre 2) : GESCO ne la tronque pas '
        'et n\'y applique ni mention, ni décision, ni seuil d\'admission.',
  );

  const FormuleSemestre(this.code, this.libelle, this.description);

  /// Avertissement affiché partout où une moyenne de semestre ou d'année peut
  /// dépasser 20 (formule C).
  static const String avertissementEchelle =
      'Formule C : les moyennes de semestre et d\'année peuvent dépasser 20. Elles '
      'ne sont pas tronquées, et aucune mention, décision, seuil d\'admission ni '
      'couleur ne leur est appliqué.';

  /// Lettre enregistrée dans la base : « A », « B » ou « C ».
  final String code;
  final String libelle;
  final String description;

  /// Formule correspondant à [code] ; [FormatException] si le code est inconnu.
  static FormuleSemestre depuisCode(String code) {
    for (final f in values) {
      if (f.code == code) return f;
    }
    throw FormatException('Formule de semestre inconnue : $code');
  }
}

/// Seuils de mentions et de décisions, modifiables sans toucher au code.
/// Stockés par année scolaire.
class ConfigResultats {
  const ConfigResultats({
    required this.seuilAdmission,
    required this.seuilBon,
    required this.mentions,
    required this.decisionsPeriode,
    required this.decisionsAnnee,
    this.absenceEgaleZero = false,
    this.exigerPeriodeComplete = false,
    this.formuleSemestre = FormuleSemestre.a,
  });

  /// Formule de la moyenne d'un semestre (collège et lycée). Une année dont la
  /// configuration ne la mentionne pas (années créées avant ce réglage) reste en A.
  final FormuleSemestre formuleSemestre;

  /// Un élève absent à une note compte pour 0 dans les moyennes. Par défaut,
  /// une absence est ignorée (jamais comptée comme zéro).
  final bool absenceEgaleZero;

  /// Un trimestre n'a de moyenne que si ses trois mois en ont une, et
  /// l'année seulement si tous ses trimestres en ont une. Par défaut, la
  /// moyenne se calcule sur les mois disponibles.
  final bool exigerPeriodeComplete;

  /// Moyenne minimale pour être admis (centièmes). Pilote les statistiques
  /// « admis / non admis » et la couleur orange.
  final int seuilAdmission;

  /// Moyenne à partir de laquelle un résultat est « bon » (couleur verte).
  final int seuilBon;

  /// Mentions (la plus haute atteinte est retenue). Sous le premier seuil :
  /// aucune mention.
  final List<Palier> mentions;

  /// Décisions pour un mois ou un trimestre.
  final List<Palier> decisionsPeriode;

  /// Décisions pour le résultat annuel.
  final List<Palier> decisionsAnnee;

  static const ConfigResultats defaut = ConfigResultats(
    seuilAdmission: 1000,
    seuilBon: 1200,
    mentions: [
      Palier(1000, 'Passable'),
      Palier(1200, 'Assez bien'),
      Palier(1400, 'Bien'),
      Palier(1600, 'Très bien'),
      Palier(1800, 'Excellent'),
    ],
    decisionsPeriode: [
      Palier(0, 'Non admis(e)'),
      Palier(1000, 'Admis(e)'),
    ],
    decisionsAnnee: [
      Palier(0, 'Redouble'),
      Palier(1000, 'Admis(e) en classe supérieure'),
    ],
  );

  /// Copie de la configuration avec les règles de calcul indiquées.
  ConfigResultats avecRegles({
    bool? absenceEgaleZero,
    bool? exigerPeriodeComplete,
    FormuleSemestre? formuleSemestre,
  }) =>
      ConfigResultats(
        seuilAdmission: seuilAdmission,
        seuilBon: seuilBon,
        mentions: mentions,
        decisionsPeriode: decisionsPeriode,
        decisionsAnnee: decisionsAnnee,
        absenceEgaleZero: absenceEgaleZero ?? this.absenceEgaleZero,
        exigerPeriodeComplete: exigerPeriodeComplete ?? this.exigerPeriodeComplete,
        formuleSemestre: formuleSemestre ?? this.formuleSemestre,
      );

  /// Mention correspondant à [moyenne] (chaîne vide si aucune).
  String mention(int moyenne) => _libelle(mentions, moyenne);

  String decisionPeriode(int moyenne) => _libelle(decisionsPeriode, moyenne);

  String decisionAnnee(int moyenne) => _libelle(decisionsAnnee, moyenne);

  NiveauResultat niveau(int moyenne) {
    if (moyenne >= seuilBon) return NiveauResultat.bon;
    if (moyenne >= seuilAdmission) return NiveauResultat.moyen;
    return NiveauResultat.insuffisant;
  }

  static String _libelle(List<Palier> paliers, int moyenne) {
    var resultat = '';
    var meilleurSeuil = -1;
    for (final palier in paliers) {
      if (palier.seuil <= moyenne && palier.seuil > meilleurSeuil) {
        resultat = palier.libelle;
        meilleurSeuil = palier.seuil;
      }
    }
    return resultat;
  }

  /// Liste des erreurs de configuration (vide si la configuration est valide).
  List<String> erreurs() {
    final e = <String>[];
    if (seuilAdmission < 0 || seuilAdmission > 2000) {
      e.add('Seuil d\'admission hors de 0 à 20.');
    }
    if (seuilBon < seuilAdmission || seuilBon > 2000) {
      e.add('Le seuil « bon » doit être entre le seuil d\'admission et 20.');
    }
    _validerPaliers('Mentions', mentions, e, exigerZero: false);
    _validerPaliers('Décisions (mois et trimestres)', decisionsPeriode, e,
        exigerZero: true);
    _validerPaliers('Décisions (année)', decisionsAnnee, e, exigerZero: true);
    return e;
  }

  static void _validerPaliers(
    String nom,
    List<Palier> paliers,
    List<String> erreurs, {
    required bool exigerZero,
  }) {
    final vus = <int>{};
    for (final p in paliers) {
      if (p.seuil < 0 || p.seuil > 2000) {
        erreurs.add('$nom : seuil hors de 0 à 20 (${formaterCentiemes(p.seuil)}).');
      }
      if (p.libelle.trim().isEmpty) {
        erreurs.add('$nom : libellé vide.');
      }
      if (!vus.add(p.seuil)) {
        erreurs.add('$nom : seuil en double (${formaterCentiemes(p.seuil)}).');
      }
    }
    if (exigerZero && !paliers.any((p) => p.seuil == 0)) {
      erreurs.add('$nom : prévoir un palier à 0,00 pour couvrir toutes les moyennes.');
    }
  }

  Map<String, Object?> toJson() => {
        'seuilAdmission': seuilAdmission,
        'seuilBon': seuilBon,
        'mentions': [for (final p in mentions) p.toJson()],
        'decisionsPeriode': [for (final p in decisionsPeriode) p.toJson()],
        'decisionsAnnee': [for (final p in decisionsAnnee) p.toJson()],
        'absenceEgaleZero': absenceEgaleZero,
        'exigerPeriodeComplete': exigerPeriodeComplete,
        'formuleSemestre': formuleSemestre.code,
      };

  String toJsonString() => jsonEncode(toJson());

  factory ConfigResultats.fromJson(Map<String, dynamic> json) {
    List<Palier> lire(String cle) => [
          for (final element in json[cle] as List<dynamic>)
            Palier.fromJson(element as Map<String, dynamic>),
        ];
    return ConfigResultats(
      seuilAdmission: json['seuilAdmission'] as int,
      seuilBon: json['seuilBon'] as int,
      mentions: lire('mentions'),
      decisionsPeriode: lire('decisionsPeriode'),
      decisionsAnnee: lire('decisionsAnnee'),
      absenceEgaleZero: json['absenceEgaleZero'] as bool? ?? false,
      exigerPeriodeComplete: json['exigerPeriodeComplete'] as bool? ?? false,
      // Absent des configurations enregistrées avant ce réglage : formule A.
      formuleSemestre: json['formuleSemestre'] == null
          ? FormuleSemestre.a
          : FormuleSemestre.depuisCode(json['formuleSemestre'] as String),
    );
  }

  factory ConfigResultats.fromJsonString(String texte) =>
      ConfigResultats.fromJson(jsonDecode(texte) as Map<String, dynamic>);
}
