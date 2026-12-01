/// Export CSV : les tables de l'échange avec une autre base de données, en
/// fichiers CSV (voir `tableur/csv.dart` pour le format) à ouvrir dans Excel ou à
/// envoyer à un autre programme.
///
/// Un fichier CSV = une table, avec **exactement les colonnes** de la table
/// d'échange du même nom (`docs/ECHANGE_BASE_DE_DONNEES.md`) ; l'élève s'y
/// reconnaît à son matricule. Rien n'est lu dans la base ici.
library;

import 'dart:convert';
import 'dart:typed_data';

import '../tableur/csv.dart';
import 'export_base_externe.dart';

/// Ce que l'on peut exporter en CSV.
enum TypeCsv {
  eleves('Élèves', 'eleves',
      'Tous les élèves inscrits de l\'année (classe, statut, parents, tuteur), un par ligne.'),
  classes('Classes', 'classes', 'Les classes de l\'année, archivées comprises, avec leurs effectifs.'),
  matieres('Matières et coefficients', 'matieres',
      'Les matières de chaque classe avec leur coefficient actuel.'),
  notes('Notes', 'notes', 'Les notes saisies : une ligne par élève, matière et mois.'),
  moyennes('Moyennes', 'moyennes',
      'La moyenne générale, le rang et la mention de chaque élève pour chaque mois, '
          'chaque période et l\'année.'),
  classements('Classements', 'classements',
      'Les mêmes colonnes que les moyennes, limitées aux élèves classés, rangées par '
          'classe, période puis rang.'),
  resultatsAnnuels('Résultats annuels', 'resultats_annuels',
      'Les résultats de fin d\'année : moyenne annuelle, rang, mention et décision.'),
  anneeComplete('Année complète (toutes les tables)', '',
      'Toutes les tables de l\'échange : un fichier par table, dans un dossier.');

  const TypeCsv(this.libelle, this.table, this.description);

  final String libelle;

  /// Nom de la table exportée (et du fichier), vide pour l'année complète.
  final String table;
  final String description;

  /// Vrai si le fichier contient aussi la note de chaque matière par période
  /// (table la plus volumineuse, seulement pour l'année complète).
  bool get avecMoyennesMatieres => this == anneeComplete;
}

/// Un fichier CSV prêt à être enregistré.
class FichierCsv {
  const FichierCsv({
    required this.nom,
    required this.table,
    required this.colonnes,
    required this.nbLignes,
    required this.octets,
  });

  /// Nom du fichier : `eleves.csv`.
  final String nom;

  /// Description de la table (pour le LISEZ-MOI).
  final TableEchange table;

  /// Noms des colonnes, dans l'ordre.
  final List<String> colonnes;

  /// Nombre de lignes de données (sans la ligne des noms de colonnes).
  final int nbLignes;
  final Uint8List octets;
}

/// L'ensemble des fichiers d'un export CSV.
class FichiersCsv {
  const FichiersCsv({
    required this.type,
    required this.nomBase,
    required this.fichiers,
    this.lisezMoi,
  });

  final TypeCsv type;

  /// Début du nom du fichier ou du dossier : `Eleves 2026-2027`.
  final String nomBase;
  final List<FichierCsv> fichiers;

  /// Texte d'explications (UTF-8 avec BOM) enregistré à côté des fichiers quand
  /// ils sont plusieurs ; null pour un fichier unique.
  final Uint8List? lisezMoi;

  int get nbLignes => fichiers.fold(0, (a, f) => a + f.nbLignes);
}

int _colonne(TableEchange t, String nom) => t.colonnes.indexWhere((c) => c.nom == nom);

/// Les élèves classés : la table des moyennes limitée aux lignes qui ont un rang,
/// par classe, dans l'ordre des étendues de la table, puis par rang.
TableEchange tableClassements(TableEchange moyennes) {
  final iClasse = _colonne(moyennes, 'classe_id');
  final iEtendue = _colonne(moyennes, 'etendue');
  final iRang = _colonne(moyennes, 'rang');
  final iMatricule = _colonne(moyennes, 'matricule');
  // Ordre d'apparition de chaque (classe, étendue) : celui du calendrier.
  final ordre = <String, int>{};
  for (final l in moyennes.lignes) {
    ordre.putIfAbsent('${l[iClasse]}|${l[iEtendue]}', () => ordre.length);
  }
  final lignes = [
    for (final l in moyennes.lignes)
      if (l[iRang] != null) l,
  ]..sort((a, b) {
      final g = ordre['${a[iClasse]}|${a[iEtendue]}']!.compareTo(ordre['${b[iClasse]}|${b[iEtendue]}']!);
      if (g != 0) return g;
      final r = (a[iRang] as int).compareTo(b[iRang] as int);
      return r != 0 ? r : '${a[iMatricule]}'.compareTo('${b[iMatricule]}');
    });
  return TableEchange(
    nom: 'classements',
    description: 'Les élèves classés (colonnes de la table moyennes), rangés par classe, '
        'étendue puis rang.',
    colonnes: moyennes.colonnes,
    lignes: lignes,
  );
}

/// Les résultats de l'année entière : les lignes de la table des moyennes dont
/// l'étendue est « annee », par classe puis rang (les élèves sans rang à la fin).
TableEchange tableResultatsAnnuels(TableEchange moyennes) {
  final iClasse = _colonne(moyennes, 'classe_id');
  final iEtendue = _colonne(moyennes, 'etendue');
  final iRang = _colonne(moyennes, 'rang');
  final iMatricule = _colonne(moyennes, 'matricule');
  final lignes = [
    for (final l in moyennes.lignes)
      if (l[iEtendue] == 'annee') l,
  ]..sort((a, b) {
      final c = (a[iClasse] as int).compareTo(b[iClasse] as int);
      if (c != 0) return c;
      final ra = a[iRang] as int?;
      final rb = b[iRang] as int?;
      if (ra != rb) {
        if (ra == null) return 1;
        if (rb == null) return -1;
        return ra.compareTo(rb);
      }
      return '${a[iMatricule]}'.compareTo('${b[iMatricule]}');
    });
  return TableEchange(
    nom: 'resultats_annuels',
    description: 'Les résultats de l\'année entière (colonnes de la table moyennes), par '
        'classe puis rang.',
    colonnes: moyennes.colonnes,
    lignes: lignes,
  );
}

FichierCsv _fichier(TableEchange t) => FichierCsv(
      nom: '${t.nom}.csv',
      table: t,
      colonnes: [for (final c in t.colonnes) c.nom],
      nbLignes: t.nbLignes,
      octets: octetsCsv([for (final c in t.colonnes) c.nom], t.lignes),
    );

/// Les fichiers CSV de [type] d'après le [paquet] de l'échange.
List<FichierCsv> fichiersCsvDe(TypeCsv type, PaquetEchange paquet) {
  final tables = switch (type) {
    TypeCsv.anneeComplete => paquet.tables,
    TypeCsv.classements => [tableClassements(paquet.table('moyennes'))],
    TypeCsv.resultatsAnnuels => [tableResultatsAnnuels(paquet.table('moyennes'))],
    _ => [paquet.table(type.table)],
  };
  return [for (final t in tables) _fichier(t)];
}

/// Texte d'explications d'un export de plusieurs fichiers.
Uint8List lisezMoiCsv(PaquetEchange paquet, List<FichierCsv> fichiers) {
  final lignes = <String>[
    'GESCO - export CSV',
    '${paquet.contexte.etablissement} - année scolaire ${paquet.contexte.annee}',
    'Format $identifiantFormatEchange, version $versionFormatEchange',
    '',
    'Chaque fichier .csv est une table : la première ligne donne les noms des colonnes.',
    'Ce sont les colonnes de l\'échange avec une autre base de données ; un élève se '
        'reconnaît à son matricule.',
    '',
    'Format des fichiers :',
    '- encodage UTF-8 avec BOM, séparateur point-virgule (;), fins de ligne CRLF ;',
    '- un champ qui contient un point-virgule, un guillemet ou un retour à la ligne est '
        'entouré de guillemets ;',
    '- les nombres décimaux s\'écrivent avec une virgule et deux décimales (15,50) ;',
    '- les dates sont au format AAAA-MM-JJ ; les cases oui/non valent 1 ou 0 ;',
    '- une case vide veut dire : pas de valeur (jamais zéro) ;',
    '- un texte qui commencerait par = ou @ est précédé d\'une apostrophe, pour qu\'Excel '
        'ne le prenne pas pour une formule.',
    '',
    for (final note in notesDeLectureEchange) '- $note',
    '',
    'Fichiers :',
    for (final f in fichiers) ...[
      '',
      '${f.nom} - ${f.table.description} (${f.nbLignes} ligne${f.nbLignes > 1 ? 's' : ''})',
      for (final c in f.table.colonnes) '    ${c.nom} : ${c.description}',
    ],
    '',
  ];
  return Uint8List.fromList([...bomUtf8, ...utf8.encode(lignes.join('\r\n'))]);
}
