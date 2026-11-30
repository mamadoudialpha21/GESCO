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

/// Valeur d'une matière pour un mois : coefficient (centièmes) et caractère
/// facultatif. Comparable par valeur.
typedef ValeurCoef = ({int coefficient, bool facultative});

/// Ancienne valeur d'une matière, valable jusqu'à [jusquAuMois] inclus.
class VersionCoef {
  const VersionCoef({
    required this.jusquAuMois,
    required this.coefficient,
    this.facultative = false,
  }) : assert(coefficient > 0);

  /// Dernier mois (numéro civil : 10, 11, 12, 1 ... 6) où cette valeur s'applique.
  final int jusquAuMois;

  /// Coefficient en centièmes (2,5 -> 250).
  final int coefficient;
  final bool facultative;

  ValeurCoef get valeur => (coefficient: coefficient, facultative: facultative);

  @override
  bool operator ==(Object other) =>
      other is VersionCoef &&
      other.jusquAuMois == jusquAuMois &&
      other.coefficient == coefficient &&
      other.facultative == facultative;

  @override
  int get hashCode => Object.hash(jusquAuMois, coefficient, facultative);

  @override
  String toString() =>
      'VersionCoef(jusqu\'au mois $jusquAuMois : $coefficient${facultative ? ', facultative' : ''})';
}

/// Rang d'un mois dans l'année scolaire : 0 pour octobre ... 8 pour juin.
/// Lève une erreur pour un numéro qui n'est pas un mois scolaire.
int rangDuMois(int mois) {
  final rang = moisScolaires.indexOf(mois);
  if (rang < 0) throw ArgumentError.value(mois, 'mois', 'mois scolaire inconnu');
  return rang;
}

/// Coefficient et caractère facultatif d'une matière pour chaque mois.
class HistoriqueCoef {
  const HistoriqueCoef({
    required this.coefficient,
    this.facultative = false,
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
      ));
      i = j + 1;
    }
    return HistoriqueCoef(
      coefficient: actuelle.coefficient,
      facultative: actuelle.facultative,
      anciennes: anciennes,
    );
  }

  /// Valeur actuelle (la plus récente).
  final int coefficient;
  final bool facultative;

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
    return (coefficient: coefficient, facultative: facultative);
  }

  /// Valeur de chacun des 9 mois scolaires (octobre -> juin).
  List<ValeurCoef> get parMois => [for (final m in moisScolaires) auMois(m)];

  /// Nouvel historique où la valeur ([coefficient], [facultative]) s'applique
  /// du mois de rang [rangDebut] (0 = octobre) à juin ; les mois d'avant sont
  /// inchangés.
  HistoriqueCoef aPartirDuRang(int rangDebut, int coefficient, bool facultative) {
    if (rangDebut < 0 || rangDebut >= moisScolaires.length) {
      throw ArgumentError.value(rangDebut, 'rangDebut', 'rang de mois hors année scolaire');
    }
    final valeurs = parMois;
    for (var i = rangDebut; i < valeurs.length; i++) {
      valeurs[i] = (coefficient: coefficient, facultative: facultative);
    }
    return HistoriqueCoef.depuisValeurs(valeurs);
  }

  /// Vrai si la valeur est la même pour tous les mois donnés.
  bool constantSur(Iterable<int> mois) {
    ValeurCoef? premiere;
    for (final m in mois) {
      final v = auMois(m);
      premiere ??= v;
      if (v != premiere) return false;
    }
    return true;
  }
}
