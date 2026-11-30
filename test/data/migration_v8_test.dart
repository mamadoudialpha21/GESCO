import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gesco/data/depots/classe_depot.dart';
import 'package:gesco/data/depots/matiere_depot.dart';
import 'package:gesco/data/gesco_database.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Migration de la version 7 vers la version 8 : archivage des classes et des
/// matières (colonne `archivee` sur `classe`, `matiere_classe` et
/// `matiere_coefficient_historique`).
///
/// La base de départ est dans l'état de la version 7 : le schéma courant privé
/// des trois colonnes `archivee`, avec des données : une classe, une matière dont
/// le coefficient a changé en décembre (une ligne d'historique), un élève, une
/// note d'octobre.
void main() {
  sqfliteFfiInit();

  const tables = ['classe', 'matiere_classe', 'matiere_coefficient_historique'];

  late Directory dossier;
  late String chemin;
  late int anneeId;
  late int classeId;
  late int matiereId;

  Future<Set<String>> colonnes(Database db, String table) async => {
        for (final c in await db.rawQuery('PRAGMA table_info($table)')) c['name'] as String,
      };

  Future<void> creerBaseV7() async {
    final gdb = await GescoDatabase.ouvrir(fabrique: databaseFactoryFfi, chemin: chemin);
    final db = gdb.db;
    anneeId = await db.insert(
        'annee_scolaire', {'libelle': '2025-2026', 'active': 1, 'cree_le': '2025-10-01'});
    classeId = await db.insert('classe', {
      'annee_id': anneeId,
      'niveau': '9e année',
      'niveau_code': 9,
      'nom': '9e A',
    });
    matiereId = await db.insert('matiere_classe', {
      'classe_id': classeId,
      'nom': 'Mathématiques',
      'coefficient': 200,
      'ordre': 0,
    });
    final eleve = await db.insert('eleve', {
      'matricule': 'M001',
      'nom': 'DIALLO',
      'prenom': 'Aminata',
      'sexe': 'F',
    });
    final inscription = await db.insert('inscription', {
      'eleve_id': eleve,
      'classe_id': classeId,
      'annee_id': anneeId,
      'date_inscription': '2025-10-01',
    });
    await db.insert('note', {
      'inscription_id': inscription,
      'matiere_id': matiereId,
      'mois': 10,
      'etat': 'saisie',
      'valeur': 1475,
      'modifie_le': '2025-10-02',
    });
    // Coefficient 2 jusqu'en novembre, 3 à partir de décembre : une ligne
    // d'historique (« jusqu'au mois 11 inclus, coefficient 200 »).
    await MatiereDepot(db).modifier(matiereId, coefficient: 300, aPartirDuMois: 12);
    // État de la version 7 : pas de colonne d'archivage.
    for (final table in tables) {
      await db.execute('ALTER TABLE $table DROP COLUMN archivee');
    }
    await db.execute('PRAGMA user_version = 7');
    await gdb.fermer();
  }

  setUp(() async {
    dossier = await Directory.systemTemp.createTemp('gesco_migration8_');
    chemin = p.join(dossier.path, 'gesco.db');
    await creerBaseV7();
  });

  tearDown(() async {
    if (dossier.existsSync()) await dossier.delete(recursive: true);
  });

  test('la base de départ est bien en version 7, sans les colonnes d\'archivage', () async {
    final lecture = await databaseFactoryFfi.openDatabase(
      chemin,
      options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
    );
    try {
      expect(await lecture.getVersion(), 7);
      for (final table in tables) {
        expect(await colonnes(lecture, table), isNot(contains('archivee')), reason: table);
      }
      expect(await lecture.query('matiere_coefficient_historique'), hasLength(1));
    } finally {
      await lecture.close();
    }
  });

  test('la mise à jour ajoute les colonnes (tout est actif) sans toucher aux données', () async {
    final gdb = await GescoDatabase.ouvrir(fabrique: databaseFactoryFfi, chemin: chemin);
    expect(await gdb.version(), GescoDatabase.versionSchema);
    expect(await gdb.verifierIntegrite(), isEmpty);
    for (final table in tables) {
      expect(await colonnes(gdb.db, table), contains('archivee'), reason: table);
      final lignes = await gdb.db.query(table);
      expect(lignes, isNotEmpty, reason: table);
      expect(lignes.every((l) => l['archivee'] == 0), isTrue, reason: table);
    }
    expect((await gdb.db.query('classe')).single['nom'], '9e A');
    final matiere = (await gdb.db.query('matiere_classe')).single;
    expect(matiere['nom'], 'Mathématiques');
    expect(matiere['coefficient'], 300);
    final historique = (await gdb.db.query('matiere_coefficient_historique')).single;
    expect(historique['coefficient'], 200);
    expect(historique['jusqu_au_mois'], 11);
    expect((await gdb.db.query('note')).single['valeur'], 1475);
    expect((await gdb.db.query('eleve')).single['matricule'], 'M001');
    await gdb.fermer();
  });

  test('une copie de précaution de la base v7 est faite avant la mise à jour', () async {
    final gdb = await GescoDatabase.ouvrir(fabrique: databaseFactoryFfi, chemin: chemin);
    await gdb.fermer();
    final copies = Directory(p.join(dossier.path, 'sauvegardes'))
        .listSync()
        .whereType<File>()
        .where((f) => p
            .basename(f.path)
            .startsWith('avant-mise-a-jour_v7-vers-v${GescoDatabase.versionSchema}_'))
        .toList();
    expect(copies, hasLength(1));
    final c = await databaseFactoryFfi.openDatabase(
      copies.single.path,
      options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
    );
    try {
      expect(await c.getVersion(), 7);
      expect(await colonnes(c, 'classe'), isNot(contains('archivee')));
      expect((await c.query('note')).single['valeur'], 1475);
    } finally {
      await c.close();
    }
  });

  test('les coefficients d\'avant la mise à jour sont conservés, rien n\'est archivé', () async {
    final gdb = await GescoDatabase.ouvrir(fabrique: databaseFactoryFfi, chemin: chemin);
    final m = (await MatiereDepot(gdb.db).lister(classeId)).single;
    expect(m.archivee, isFalse);
    expect([for (final mois in [10, 11, 12, 1, 6]) m.coefficientAu(mois)],
        [200, 200, 300, 300, 300]);
    expect([for (final mois in [10, 11, 12, 1, 6]) m.archiveeAu(mois)],
        [false, false, false, false, false]);
    final classes = await ClasseDepot(gdb.db).lister(anneeId);
    expect(classes.single.classe.archivee, isFalse);
    await gdb.fermer();
  });

  test('après la mise à jour, l\'archivage fonctionne et survit à la réouverture', () async {
    var gdb = await GescoDatabase.ouvrir(fabrique: databaseFactoryFfi, chemin: chemin);
    // Octobre est noté : par défaut, l'archivage commencerait en novembre ; on
    // choisit février, et le coefficient 2 puis 3 d'avant reste en place.
    await MatiereDepot(gdb.db).archiver(matiereId, aPartirDuMois: 2);
    await ClasseDepot(gdb.db).archiver(classeId);
    await gdb.fermer();

    gdb = await GescoDatabase.ouvrir(fabrique: databaseFactoryFfi, chemin: chemin);
    final m = (await MatiereDepot(gdb.db).lister(classeId)).single;
    expect([for (final mois in [10, 11, 12, 1, 2, 3, 6]) m.archiveeAu(mois)],
        [false, false, false, false, true, true, true]);
    expect([for (final mois in [10, 11, 12, 1, 2, 6]) m.coefficientAu(mois)],
        [200, 200, 300, 300, 300, 300]);
    expect(m.archivee, isTrue);
    // La classe archivée est masquée dans l'année en cours, mais présente.
    expect(await ClasseDepot(gdb.db).lister(anneeId), isEmpty);
    expect((await ClasseDepot(gdb.db).lister(anneeId, inclureArchivees: true)).single.classe.archivee,
        isTrue);
    expect((await gdb.db.query('note')).single['valeur'], 1475);
    expect(await gdb.verifierIntegrite(), isEmpty);
    await gdb.fermer();
  });

  test('la migration se rejoue sans erreur et sans rien perdre', () async {
    var gdb = await GescoDatabase.ouvrir(fabrique: databaseFactoryFfi, chemin: chemin);
    await MatiereDepot(gdb.db).archiver(matiereId, aPartirDuMois: 2);
    await ClasseDepot(gdb.db).archiver(classeId);
    await GescoDatabase.migrations[8]!(gdb.db);
    await gdb.fermer();

    gdb = await GescoDatabase.ouvrir(fabrique: databaseFactoryFfi, chemin: chemin);
    expect(await gdb.version(), GescoDatabase.versionSchema);
    final m = (await MatiereDepot(gdb.db).lister(classeId)).single;
    expect(m.archiveeAu(1), isFalse);
    expect(m.archiveeAu(2), isTrue);
    expect((await gdb.db.query('classe')).single['archivee'], 1);
    await gdb.fermer();
  });

  test('une base v7 dont une seule table a déjà la colonne est mise à jour sans erreur', () async {
    // Une table a déjà la colonne (essai antérieur interrompu) : la migration ne
    // rajoute que ce qui manque.
    var gdb = await GescoDatabase.ouvrir(fabrique: databaseFactoryFfi, chemin: chemin);
    await gdb.db.execute('PRAGMA user_version = 7');
    await gdb.fermer();
    final seule = await databaseFactoryFfi.openDatabase(
      chemin,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    await seule.execute('ALTER TABLE classe DROP COLUMN archivee');
    await seule.execute('ALTER TABLE matiere_classe DROP COLUMN archivee');
    await seule.execute('PRAGMA user_version = 7');
    await seule.close();

    gdb = await GescoDatabase.ouvrir(fabrique: databaseFactoryFfi, chemin: chemin);
    for (final table in tables) {
      expect(await colonnes(gdb.db, table), contains('archivee'), reason: table);
    }
    expect((await gdb.db.query('matiere_classe')).single['coefficient'], 300);
    await gdb.fermer();
  });
}
