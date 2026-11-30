/// Migration du schéma de la version 6 vers la version 7.
///
/// Historique des coefficients : une table `matiere_coefficient_historique`
/// est créée. Elle garde les valeurs **anciennes** du coefficient (et du
/// caractère facultatif) d'une matière de classe, « jusqu'au mois M inclus » :
/// un coefficient modifié en cours d'année ne s'applique qu'à partir d'un mois
/// choisi, les mois déjà notés gardent l'ancien. La valeur actuelle reste dans
/// `matiere_classe`.
///
/// La table est créée vide : une matière sans historique a le même coefficient
/// toute l'année, exactement comme avant la migration. Aucune donnée existante
/// n'est modifiée ni supprimée. La création est faite seulement si la table
/// manque : la migration peut être rejouée sans erreur et sans rien perdre.
library;

import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Table de l'historique des coefficients (créée seulement si elle manque).
const String tableHistoriqueCoefficients = '''
  CREATE TABLE IF NOT EXISTS matiere_coefficient_historique (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    matiere_id INTEGER NOT NULL REFERENCES matiere_classe(id) ON DELETE CASCADE,
    jusqu_au_mois INTEGER NOT NULL CHECK (jusqu_au_mois IN (1, 2, 3, 4, 5, 6, 10, 11, 12)),
    coefficient INTEGER NOT NULL CHECK (coefficient > 0),
    facultative INTEGER NOT NULL DEFAULT 0 CHECK (facultative IN (0, 1)),
    UNIQUE (matiere_id, jusqu_au_mois)
  )
''';

/// Applique la migration.
Future<void> appliquerMigrationV7(Database db) async {
  await db.execute(tableHistoriqueCoefficients);
}
