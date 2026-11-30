import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gesco/data/depots/matiere_depot.dart';
import 'package:gesco/data/gesco_database.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Migration de la version 6 vers la version 7 : table de l'historique des
/// coefficients (puis, ensuite, les migrations suivantes : voir
/// `migration_v8_test.dart`).
///
/// La base de départ est dans l'état de la version 6 telle que l'application l'a
/// livrée avant ce lot : le schéma courant sans la table
/// `matiere_coefficient_historique`, avec des données (classe, matière avec son
/// coefficient, élève, une note d'octobre).
void main() {
  sqfliteFfiInit();

  late Directory dossier;
  late String chemin;
  late int classeId;
  late int matiereId;

  Future<void> creerBaseV6() async {
    final gdb = await GescoDatabase.ouvrir(fabrique: databaseFactoryFfi, chemin: chemin);
    final db = gdb.db;
    final annee = await db.insert(
        'annee_scolaire', {'libelle': '2025-2026', 'active': 1, 'cree_le': '2025-10-01'});
    classeId = await db.insert('classe', {
      'annee_id': annee,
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
      'annee_id': annee,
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
    // État de la version 6 : pas de table d'historique.
    await db.execute('DROP TABLE matiere_coefficient_historique');
    await db.execute('PRAGMA user_version = 6');
    await gdb.fermer();
  }

  setUp(() async {
    dossier = await Directory.systemTemp.createTemp('gesco_migration7_');
    chemin = p.join(dossier.path, 'gesco.db');
    await creerBaseV6();
  });

  tearDown(() async {
    if (dossier.existsSync()) await dossier.delete(recursive: true);
  });

  test('la base de départ est bien en version 6, sans la table', () async {
    final lecture = await databaseFactoryFfi.openDatabase(
      chemin,
      options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
    );
    try {
      expect(await lecture.getVersion(), 6);
      final tables = await lecture.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table' "
        "AND name = 'matiere_coefficient_historique'",
      );
      expect(tables, isEmpty);
    } finally {
      await lecture.close();
    }
  });

  test('la base est mise à jour (table des coefficients créée vide), données intactes', () async {
    final gdb = await GescoDatabase.ouvrir(fabrique: databaseFactoryFfi, chemin: chemin);
    expect(await gdb.version(), GescoDatabase.versionSchema);
    expect(await gdb.verifierIntegrite(), isEmpty);
    expect(await gdb.db.query('matiere_coefficient_historique'), isEmpty);
    expect((await gdb.db.query('classe')).single['nom'], '9e A');
    final matiere = (await gdb.db.query('matiere_classe')).single;
    expect(matiere['nom'], 'Mathématiques');
    expect(matiere['coefficient'], 200);
    expect((await gdb.db.query('note')).single['valeur'], 1475);
    expect((await gdb.db.query('eleve')).single['matricule'], 'M001');
    await gdb.fermer();
  });

  test('une copie de précaution de la base v6 est faite avant la mise à jour', () async {
    final gdb = await GescoDatabase.ouvrir(fabrique: databaseFactoryFfi, chemin: chemin);
    await gdb.fermer();
    final copies = Directory(p.join(dossier.path, 'sauvegardes'))
        .listSync()
        .whereType<File>()
        .where((f) => p.basename(f.path).startsWith('avant-mise-a-jour_v6-vers-v${GescoDatabase.versionSchema}_'))
        .toList();
    expect(copies, hasLength(1));
    final c = await databaseFactoryFfi.openDatabase(
      copies.single.path,
      options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
    );
    try {
      expect(await c.getVersion(), 6);
      expect((await c.query('note')).single['valeur'], 1475);
    } finally {
      await c.close();
    }
  });

  test('après la mise à jour, un changement à partir de décembre garde octobre et novembre',
      () async {
    final gdb = await GescoDatabase.ouvrir(fabrique: databaseFactoryFfi, chemin: chemin);
    final depot = MatiereDepot(gdb.db);
    // Octobre est déjà noté : l'ancien coefficient y reste.
    expect(await depot.premierMoisCoefficientModifiable(matiereId), 11);
    await depot.modifier(matiereId, coefficient: 300, aPartirDuMois: 12);
    await gdb.fermer();

    final rouvert = await GescoDatabase.ouvrir(fabrique: databaseFactoryFfi, chemin: chemin);
    final m = (await MatiereDepot(rouvert.db).lister(classeId)).single;
    expect(m.coefficient, 300);
    expect([for (final mois in [10, 11, 12, 1, 6]) m.coefficientAu(mois)],
        [200, 200, 300, 300, 300]);
    expect((await rouvert.db.query('note')).single['valeur'], 1475);
    expect(await rouvert.verifierIntegrite(), isEmpty);
    await rouvert.fermer();
  });

  test('sans changement de coefficient, les matières valent leur coefficient toute l\'année',
      () async {
    final gdb = await GescoDatabase.ouvrir(fabrique: databaseFactoryFfi, chemin: chemin);
    final m = (await MatiereDepot(gdb.db).lister(classeId)).single;
    expect(m.anciennes, isEmpty);
    for (final mois in [10, 11, 12, 1, 2, 3, 4, 5, 6]) {
      expect(m.coefficientAu(mois), 200, reason: 'mois $mois');
    }
    await gdb.fermer();
  });

  test('la migration se rejoue sans erreur et rouvrir la base ne la refait pas', () async {
    var gdb = await GescoDatabase.ouvrir(fabrique: databaseFactoryFfi, chemin: chemin);
    await MatiereDepot(gdb.db).modifier(matiereId, coefficient: 300, aPartirDuMois: 3);
    await GescoDatabase.migrations[7]!(gdb.db);
    expect((await MatiereDepot(gdb.db).lister(classeId)).single.anciennes, hasLength(1));
    await gdb.fermer();
    gdb = await GescoDatabase.ouvrir(fabrique: databaseFactoryFfi, chemin: chemin);
    expect(await gdb.version(), GescoDatabase.versionSchema);
    final m = (await MatiereDepot(gdb.db).lister(classeId)).single;
    expect(m.coefficientAu(2), 200);
    expect(m.coefficientAu(3), 300);
    await gdb.fermer();
  });

  test('une base déjà passée par le premier essai (v6 avec la table) est mise à jour sans rien perdre',
      () async {
    // Cas d'une base créée par une version intermédiaire qui avait déjà la table
    // dans la version 6 : la table existe, avec un historique, et la base se
    // déclare en version 6. La migration vers la version 7 ne doit pas la vider.
    var gdb = await GescoDatabase.ouvrir(fabrique: databaseFactoryFfi, chemin: chemin);
    await MatiereDepot(gdb.db).modifier(matiereId, coefficient: 300, aPartirDuMois: 12);
    await gdb.db.execute('PRAGMA user_version = 6');
    await gdb.fermer();

    gdb = await GescoDatabase.ouvrir(fabrique: databaseFactoryFfi, chemin: chemin);
    expect(await gdb.version(), GescoDatabase.versionSchema);
    final m = (await MatiereDepot(gdb.db).lister(classeId)).single;
    expect(m.coefficient, 300);
    expect(m.coefficientAu(11), 200, reason: 'l\'historique existant est conservé');
    expect(m.coefficientAu(12), 300);
    await gdb.fermer();
  });
}
