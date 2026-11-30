/// Historique du coefficient d'une matière au cours de l'année.
///
/// Un coefficient (ou le caractère facultatif d'une matière) peut changer en
/// cours d'année. Les mois déjà notés gardent le coefficient avec lequel ils
/// ont été calculés : le changement ne s'applique qu'à partir d'un mois choisi.
///
/// Représentation : la matière porte sa valeur **actuelle** (la plus récente) ;
/// les valeurs **anciennes** sont des versions « jusqu'au mois M inclus »,
/// rangées dans l'ordre de l'année scolaire (octobre -> juin). Un mois qui n'est
/// couvert par aucune version ancienne utilise la valeur actuelle. Une matière
/// sans historique a donc la même valeur toute l'année.
library;

import 'periodes.dart';

/// Valeur d'une matière pour un mois : coefficient (centièmes), caractère
/// facultatif et statut archivé. Comparable par valeur.
///
/// Une matière **archivée** un mois donné n'est plus attendue ce mois-là : elle
/// n'est plus proposée à la saisie, ne compte plus dans les moyennes et ne rend
/// plus un mois « incomplet ». Les mois d'avant gardent la matière telle quelle.
typedef ValeurCoef = ({int coefficient, bool facultative, bool archivee});

/// Ancienne valeur d'une matière, valable jusqu'à [jusquAuMois] inclus.
class VersionCoef {
  const VersionCoef({
    required this.jusquAuMois,
    required this.coefficient,
    this.facultative = false,
    this.archivee = false,
  }) : assert(coefficient > 0);

  /// Dernier mois (numéro civil : 10, 11, 12, 1 ... 6) où cette valeur s'applique.
  final int jusquAuMois;

  /// Coefficient en centièmes (2,5 -> 250).
  final int coefficient;
  final bool facultative;
  final bool archivee;

  ValeurCoef get valeur =>
      (coefficient: coefficient, facultative: facultative, archivee: archivee);

  @override
  bool operator ==(Object other) =>
      other is VersionCoef &&
      other.jusquAuMois == jusquAuMois &&
      other.coefficient == coefficient &&
      other.facultative == facultative &&
      other.archivee == archivee;

  @override
  int get hashCode => Object.hash(jusquAuMois, coefficient, facultative, archivee);

  @override
  String toString() => 'VersionCoef(jusqu\'au mois $jusquAuMois : $coefficient'
      '${facultative ? ', facultative' : ''}${archivee ? ', archivée' : ''})';
}

/// Rang d'un mois dans l'année scolaire : 0 pour octobre ... 8 pour juin.
/// Lève une erreur pour un numéro qui n'est pas un mois scolaire.
int rangDuMois(int mois) {
  final rang = moisScolaires.indexOf(mois);
  if (rang < 0) throw ArgumentError.value(mois, 'mois', 'mois scolaire inconnu');
  return rang;
}

/// Coefficient, caractère facultatif et statut archivé d'une matière pour chaque
/// mois.
class HistoriqueCoef {
  const HistoriqueCoef({
    required this.coefficient,
    this.facultative = false,
    this.archivee = false,
    this.anciennes = const [],
  }) : assert(coefficient > 0);

  /// Reconstruit un historique à partir d'une valeur par mois scolaire
  /// (9 valeurs, octobre -> juin) : la dernière est la valeur actuelle, les
  /// mois qui diffèrent avant elle forment les versions anciennes.
  factory HistoriqueCoef.depuisValeurs(List<ValeurCoef> valeurs) {
    assert(valeurs.length == moisScolaires.length);
    final actuelle = valeurs.last;
    var fin = valeurs.length - 1;
    while (fin >= 0 && valeurs[fin] == actuelle) {
      fin--;
    }
    final anciennes = <VersionCoef>[];
    var i = 0;
    while (i <= fin) {
      var j = i;
      while (j + 1 <= fin && valeurs[j + 1] == valeurs[i]) {
        j++;
      }
      anciennes.add(VersionCoef(
        jusquAuMois: moisScolaires[j],
        coefficient: valeurs[i].coefficient,
        facultative: valeurs[i].facultative,
        archivee: valeurs[i].archivee,
      ));
      i = j + 1;
    }
    return HistoriqueCoef(
      coefficient: actuelle.coefficient,
      facultative: actuelle.facultative,
      archivee: actuelle.archivee,
      anciennes: anciennes,
    );
  }

  /// Valeur actuelle (la plus récente).
  final int coefficient;
  final bool facultative;

  /// Vrai si la matière est archivée à la fin de l'année (valeur actuelle).
  final bool archivee;

  /// Versions anciennes, de la plus ancienne à la plus récente.
  final List<VersionCoef> anciennes;

  /// Vrai si la valeur change au cours de l'année.
  bool get aUnHistorique => anciennes.isNotEmpty;

  /// Valeur en vigueur pour un mois.
  ValeurCoef auMois(int mois) {
    final rang = rangDuMois(mois);
    for (final v in anciennes) {
      if (rang <= rangDuMois(v.jusquAuMois)) return v.valeur;
    }
    return (coefficient: coefficient, facultative: facultative, archivee: archivee);
  }

  /// Valeur de chacun des 9 mois scolaires (octobre -> juin).
  List<ValeurCoef> get parMois => [for (final m in moisScolaires) auMois(m)];

  /// Nouvel historique où le coefficient et le caractère facultatif s'appliquent
  /// du mois de rang [rangDebut] (0 = octobre) à juin ; les mois d'avant sont
  /// inchangés, et le statut archivé de chaque mois aussi.
  HistoriqueCoef aPartirDuRang(int rangDebut, int coefficient, bool facultative) =>
      _depuisRang(rangDebut, coefficient: coefficient, facultative: facultative);

  /// Nouvel historique où la matière est archivée ([archivee] vrai) ou
  /// restaurée (faux) du mois de rang [rangDebut] à juin ; les mois d'avant
  /// sont inchangés, et le coefficient de chaque mois aussi.
  HistoriqueCoef archiveeAPartirDuRang(int rangDebut, bool archivee) =>
      _depuisRang(rangDebut, archivee: archivee);

  HistoriqueCoef _depuisRang(
    int rangDebut, {
    int? coefficient,
    bool? facultative,
    bool? archivee,
  }) {
    if (rangDebut < 0 || rangDebut >= moisScolaires.length) {
      throw ArgumentError.value(rangDebut, 'rangDebut', 'rang de mois hors année scolaire');
    }
    final valeurs = parMois;
    for (var i = rangDebut; i < valeurs.length; i++) {
      valeurs[i] = (
        coefficient: coefficient ?? valeurs[i].coefficient,
        facultative: facultative ?? valeurs[i].facultative,
        archivee: archivee ?? valeurs[i].archivee,
      );
    }
    return HistoriqueCoef.depuisValeurs(valeurs);
  }

  /// Vrai si la matière est archivée pour **tous** les mois donnés (faux pour
  /// une liste vide).
  bool archiveeSur(Iterable<int> mois) {
    var vu = false;
    for (final m in mois) {
      vu = true;
      if (!auMois(m).archivee) return false;
    }
    return vu;
  }

  /// Le même historique sans le statut archivé : seuls le coefficient et le
  /// caractère facultatif y varient. Sert à afficher les changements de
  /// coefficient sans y mêler les archivages.
  HistoriqueCoef get sansArchivage => HistoriqueCoef.depuisValeurs([
        for (final v in parMois)
          (coefficient: v.coefficient, facultative: v.facultative, archivee: false),
      ]);

  /// Vrai si le coefficient et le caractère facultatif sont les mêmes pour tous
  /// les mois donnés (l'archivage n'entre pas en compte).
  bool constantSur(Iterable<int> mois) {
    (int, bool)? premiere;
    for (final m in mois) {
      final v = auMois(m);
      final courante = (v.coefficient, v.facultative);
      premiere ??= courante;
      if (courante != premiere) return false;
    }
    return true;
  }
}
