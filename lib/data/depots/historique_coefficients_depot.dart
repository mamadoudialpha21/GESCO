import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../domain/historique_coefficients.dart';
import '../../domain/periodes.dart';
import '../erreurs.dart';

/// Lecture et écriture de l'historique des coefficients d'une matière de classe.
///
/// La valeur actuelle (coefficient, caractère facultatif) reste dans
/// `matiere_classe` ; les valeurs anciennes, « jusqu'au mois M inclus », sont
/// dans `matiere_coefficient_historique`. Voir `domain/historique_coefficients`.
///
/// Règle de protection : un mois qui a déjà des notes (ou une évaluation) pour
/// la matière, ou que la classe a verrouillé, garde le coefficient avec lequel
/// il a été calculé. Un changement ne peut donc s'appliquer qu'à partir du
/// mois qui suit le dernier mois déjà noté ou verrouillé.
class HistoriqueCoefficients {
  HistoriqueCoefficients._();

  /// Nombre de mois scolaires (octobre -> juin).
  static const int nbMois = 9;

  /// Valeurs anciennes de toutes les matières d'une classe, par identifiant de
  /// matière, de la plus ancienne à la plus récente.
  static Future<Map<int, List<VersionCoef>>> lireClasse(DatabaseExecutor db, int classeId) async {
    final lignes = await db.rawQuery(
      'SELECT h.matiere_id, h.jusqu_au_mois, h.coefficient, h.facultative, h.archivee '
      'FROM matiere_coefficient_historique h '
      'JOIN matiere_classe m ON m.id = h.matiere_id '
      'WHERE m.classe_id = ?',
      [classeId],
    );
    return _grouper(lignes);
  }

  /// Valeurs anciennes d'une matière, de la plus ancienne à la plus récente.
  static Future<List<VersionCoef>> lire(DatabaseExecutor db, int matiereId) async {
    final lignes = await db.query(
      'matiere_coefficient_historique',
      columns: ['matiere_id', 'jusqu_au_mois', 'coefficient', 'facultative', 'archivee'],
      where: 'matiere_id = ?',
      whereArgs: [matiereId],
    );
    return _grouper(lignes)[matiereId] ?? const [];
  }

  static Map<int, List<VersionCoef>> _grouper(List<Map<String, Object?>> lignes) {
    final parMatiere = <int, List<VersionCoef>>{};
    for (final l in lignes) {
      parMatiere.putIfAbsent(l['matiere_id'] as int, () => []).add(VersionCoef(
            jusquAuMois: l['jusqu_au_mois'] as int,
            coefficient: l['coefficient'] as int,
            facultative: ((l['facultative'] as int?) ?? 0) == 1,
            archivee: ((l['archivee'] as int?) ?? 0) == 1,
          ));
    }
    for (final versions in parMatiere.values) {
      versions.sort((a, b) => rangDuMois(a.jusquAuMois).compareTo(rangDuMois(b.jusquAuMois)));
    }
    return parMatiere;
  }

  /// Rang (0 = octobre ... 8 = juin) du dernier mois qui a déjà des notes ou
  /// une évaluation pour la matière, ou que la classe a verrouillé ; null si
  /// aucun mois n'est touché.
  static Future<int?> dernierRangTouche(DatabaseExecutor db, int matiereId) async {
    final lignes = await db.rawQuery(
      'SELECT mois FROM note WHERE matiere_id = ? '
      'UNION SELECT mois FROM evaluation WHERE matiere_id = ? '
      'UNION SELECT v.mois FROM verrou_notes v '
      '  JOIN matiere_classe m ON m.classe_id = v.classe_id WHERE m.id = ?',
      [matiereId, matiereId, matiereId],
    );
    int? dernier;
    for (final l in lignes) {
      final rang = moisScolaires.indexOf(l['mois'] as int);
      if (rang >= 0 && (dernier == null || rang > dernier)) dernier = rang;
    }
    return dernier;
  }

  /// Premier rang où le coefficient de la matière peut commencer à changer
  /// (0 = octobre : aucun mois n'est touché). Vaut [nbMois] quand tous les
  /// mois sont déjà notés ou verrouillés.
  static Future<int> premierRangLibre(DatabaseExecutor db, int matiereId) async =>
      ((await dernierRangTouche(db, matiereId)) ?? -1) + 1;

  /// Remplace la valeur de la matière à partir du mois de rang [rangDebut] :
  /// met à jour la valeur actuelle et l'historique. Les mois d'avant gardent
  /// leur coefficient. Refuse un début qui toucherait un mois déjà noté ou
  /// verrouillé. Ne fait rien si la valeur demandée est déjà celle de tous les
  /// mois à partir de [rangDebut].
  static Future<void> appliquer(
    DatabaseExecutor db,
    int matiereId, {
    required int coefficient,
    required bool facultative,
    required int rangDebut,
    required String nomMatiere,
  }) async {
    final libre = await premierRangLibre(db, matiereId);
    if (libre >= nbMois) {
      throw ErreurGesco(
        'Le coefficient de « $nomMatiere » ne peut plus changer dans cette classe : '
        'tous les mois ont déjà des notes ou sont verrouillés.',
      );
    }
    if (rangDebut < libre) {
      throw ErreurGesco(
        'Le nouveau coefficient de « $nomMatiere » ne peut pas s\'appliquer à partir de '
        '${libelleMois(moisScolaires[rangDebut])} : ${libelleMois(moisScolaires[libre - 1])} '
        'a déjà des notes ou est verrouillé et garde l\'ancien coefficient. '
        'Choisissez ${libelleMois(moisScolaires[libre])} ou un mois suivant.',
      );
    }
    final avant = await _lireMatiere(db, matiereId);
    final apres = avant.aPartirDuRang(rangDebut, coefficient, facultative);
    await ecrire(db, matiereId, apres);
  }

  /// Archive ([archivee] vrai) ou restaure (faux) la matière à partir du mois
  /// de rang [rangDebut] (0 = octobre) : les mois d'avant gardent leur statut,
  /// donc leurs moyennes, classements et bulletins ne changent pas. Refuse un
  /// début qui toucherait un mois déjà noté ou verrouillé (la matière y est
  /// encore attendue ou y a des notes).
  static Future<void> appliquerArchivage(
    DatabaseExecutor db,
    int matiereId, {
    required bool archivee,
    required int rangDebut,
    required String nomMatiere,
  }) async {
    final participe = archivee ? 'archivée' : 'restaurée';
    final libre = await premierRangLibre(db, matiereId);
    if (libre >= nbMois) {
      throw ErreurGesco(
        'La matière « $nomMatiere » ne peut plus être $participe dans cette classe : '
        'tous les mois ont déjà des notes ou sont verrouillés.',
      );
    }
    if (rangDebut < libre) {
      throw ErreurGesco(
        'La matière « $nomMatiere » ne peut pas être $participe à partir de '
        '${libelleMois(moisScolaires[rangDebut])} : ${libelleMois(moisScolaires[libre - 1])} '
        'a déjà des notes ou est verrouillé et garde son statut. '
        'Choisissez ${libelleMois(moisScolaires[libre])} ou un mois suivant.',
      );
    }
    final avant = await _lireMatiere(db, matiereId);
    await ecrire(db, matiereId, avant.archiveeAPartirDuRang(rangDebut, archivee));
  }

  static Future<HistoriqueCoef> _lireMatiere(DatabaseExecutor db, int matiereId) async {
    final lignes = await db.query(
      'matiere_classe',
      columns: ['coefficient', 'facultative', 'archivee'],
      where: 'id = ?',
      whereArgs: [matiereId],
    );
    if (lignes.isEmpty) throw const ErreurGesco('Matière introuvable.');
    return HistoriqueCoef(
      coefficient: lignes.first['coefficient'] as int,
      facultative: ((lignes.first['facultative'] as int?) ?? 0) == 1,
      archivee: ((lignes.first['archivee'] as int?) ?? 0) == 1,
      anciennes: await lire(db, matiereId),
    );
  }

  /// Enregistre l'historique complet d'une matière (valeur actuelle et valeurs
  /// anciennes), en remplaçant celui qui existait.
  static Future<void> ecrire(DatabaseExecutor db, int matiereId, HistoriqueCoef h) async {
    await db.update(
      'matiere_classe',
      {
        'coefficient': h.coefficient,
        'facultative': h.facultative ? 1 : 0,
        'archivee': h.archivee ? 1 : 0,
      },
      where: 'id = ?',
      whereArgs: [matiereId],
    );
    await db.delete(
      'matiere_coefficient_historique',
      where: 'matiere_id = ?',
      whereArgs: [matiereId],
    );
    for (final v in h.anciennes) {
      await db.insert('matiere_coefficient_historique', {
        'matiere_id': matiereId,
        'jusqu_au_mois': v.jusquAuMois,
        'coefficient': v.coefficient,
        'facultative': v.facultative ? 1 : 0,
        'archivee': v.archivee ? 1 : 0,
      });
    }
  }
}
