/// Migration du schéma de la version 5 vers la version 6.
///
/// Bulletin « Modèle Guinée » : l'en-tête et le pied du bulletin ne contiennent
/// plus aucune valeur écrite dans le programme, tout vient de la fiche de
/// l'établissement. Sept colonnes y sont ajoutées :
///
/// - `ministere` : code du ministère imprimé en haut à gauche (« MEPU-A ») ;
/// - `ire` : inspection régionale de l'éducation (« CONAKRY ») ;
/// - `dep_dce` : direction préfectorale ou communale (« TOMBOLIA ») ;
/// - `ville` : ville imprimée devant la date en bas du bulletin ;
/// - `drapeau` : image du drapeau (le drapeau de la Guinée dessiné par
///   l'application est utilisé tant qu'aucune image n'est choisie) ;
/// - `titre_signataire` : « Le Directeur Général » par défaut ;
/// - `couleur_tableau` : couleur de l'en-tête du tableau (#RRGGBB).
///
/// Toutes les colonnes sont ajoutées avec une valeur par défaut : aucune
/// donnée existante n'est modifiée ni supprimée.
///
/// Historique des coefficients : une table `matiere_coefficient_historique`
/// est créée. Elle garde les valeurs **anciennes** du coefficient (et du
/// caractère facultatif) d'une matière de classe, « jusqu'au mois M inclus » :
/// un coefficient modifié en cours d'année ne s'applique qu'à partir d'un mois
/// choisi, les mois déjà notés gardent l'ancien. La valeur actuelle reste dans
/// `matiere_classe`. La table est créée vide : une matière sans historique a
/// le même coefficient toute l'année, exactement comme avant la migration.
library;

import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Colonnes ajoutées à `etablissement` : nom et définition SQL.
const List<(String, String)> colonnesV6 = [
  ('ministere', "TEXT NOT NULL DEFAULT ''"),
  ('ire', "TEXT NOT NULL DEFAULT ''"),
  ('dep_dce', "TEXT NOT NULL DEFAULT ''"),
  ('ville', "TEXT NOT NULL DEFAULT ''"),
  ('drapeau', 'BLOB'),
  ('titre_signataire', "TEXT NOT NULL DEFAULT 'Le Directeur Général'"),
  ('couleur_tableau', "TEXT NOT NULL DEFAULT '#C2258F'"),
];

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

/// Applique la migration : n'ajoute que les colonnes qui manquent et ne crée
/// la table d'historique que si elle manque, ce qui permet de rejouer la
/// migration sans erreur et sans rien perdre.
Future<void> appliquerMigrationV6(Database db) async {
  final existantes = {
    for (final c in await db.rawQuery('PRAGMA table_info(etablissement)')) c['name'] as String,
  };
  for (final (nom, definition) in colonnesV6) {
    if (existantes.contains(nom)) continue;
    await db.execute('ALTER TABLE etablissement ADD COLUMN $nom $definition');
  }
  await db.execute(tableHistoriqueCoefficients);
}
