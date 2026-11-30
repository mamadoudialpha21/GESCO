/// Migration du schéma de la version 7 vers la version 8.
///
/// Archivage des classes et des matières : une colonne `archivee` (0 = active,
/// 1 = archivée) est ajoutée à `classe` et à `matiere_classe`, et à
/// `matiere_coefficient_historique` (une matière peut être archivée à partir
/// d'un mois, comme son coefficient peut changer à partir d'un mois).
///
/// Toutes les lignes existantes valent 0 (active) : rien n'est caché, aucune
/// donnée n'est modifiée ni supprimée. Une colonne n'est ajoutée que si elle
/// manque : la migration peut être rejouée sans erreur et sans rien perdre.
library;

import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Applique la migration.
Future<void> appliquerMigrationV8(Database db) async {
  for (final table in const [
    'classe',
    'matiere_classe',
    'matiere_coefficient_historique',
  ]) {
    final colonnes = {
      for (final c in await db.rawQuery('PRAGMA table_info($table)')) c['name'] as String,
    };
    if (!colonnes.contains('archivee')) {
      await db.execute('ALTER TABLE $table ADD COLUMN archivee INTEGER NOT NULL DEFAULT 0');
    }
  }
}
