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

/// Applique la migration : n'ajoute que les colonnes qui manquent, ce qui
/// permet de rejouer la migration sans erreur et sans rien perdre.
Future<void> appliquerMigrationV6(Database db) async {
  final existantes = {
    for (final c in await db.rawQuery('PRAGMA table_info(etablissement)')) c['name'] as String,
  };
  for (final (nom, definition) in colonnesV6) {
    if (existantes.contains(nom)) continue;
    await db.execute('ALTER TABLE etablissement ADD COLUMN $nom $definition');
  }
}
