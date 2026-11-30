import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gesco/data/depots/etablissement_depot.dart';
import 'package:gesco/data/depots/matiere_depot.dart';
import 'package:gesco/data/erreurs.dart';
import 'package:gesco/data/gesco_database.dart';
import 'package:gesco/data/modeles_donnees.dart';
import 'package:gesco/data/schema.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Migration de la version 5 vers la version 6 : champs de l'établissement du
/// bulletin « Modèle Guinée » (ministère, IRE, DEP/DCE, ville, drapeau, titre
/// du signataire, couleur du tableau). La base de départ est en version 5 ; elle
/// passe ensuite par les migrations suivantes (version 7 : historique des
/// coefficients), voir aussi `migration_v7_test.dart`.
void main() {
  sqfliteFfiInit();

  late Directory dossier;
  late String chemin;
  late int annee;
  final logo = File('test/assets/logo_exemple.png').readAsBytesSync();

  /// Crée une base à la version 5 (l'état de l'application avant ce lot),
  /// avec un établissement déjà renseigné et quelques données.
  Future<void> creerBaseV5() async {
    final v5 = await databaseFactoryFfi.openDatabase(
      chemin,
      options: OpenDatabaseOptions(
        version: 5,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, version) async {
          for (final instruction in schemaV1) {
            await db.execute(instruction);
          }
          await db.insert('etablissement', {'id': 1});
          for (var v = 2; v <= 5; v++) {
            await GescoDatabase.migrations[v]!(db);
          }
        },
      ),
    );
    await v5.update(
      'etablissement',
      {
        'nom': 'Groupe Scolaire Nialy',
        'adresse': 'Tombolia, Conakry',
        'telephone': '+224 622 00 00 00',
        'email': 'contact@nialy.example',
        'directeur': 'M. Camara',
        'devise': 'Travail - Justice - Solidarité',
        'logo': logo,
      },
      where: 'id = 1',
    );
    annee = await v5.insert(
        'annee_scolaire', {'libelle': '2025-2026', 'active': 1, 'cree_le': '2025-10-01'});
    final classe = await v5.insert('classe', {
      'annee_id': annee,
      'niveau': '9e année',
      'niveau_code': 9,
      'nom': '9e A',
    });
    final matiere = await v5.insert('matiere_classe', {
      'classe_id': classe,
      'nom': 'Mathématiques',
      'coefficient': 200,
      'ordre': 0,
    });
    // Une note d'octobre, saisie avant la migration.
    final eleve = await v5.insert('eleve', {
      'matricule': 'M001',
      'nom': 'DIALLO',
      'prenom': 'Aminata',
      'sexe': 'F',
    });
    final inscription = await v5.insert('inscription', {
      'eleve_id': eleve,
      'classe_id': classe,
      'annee_id': annee,
      'date_inscription': '2025-10-01',
    });
    await v5.insert('note', {
      'inscription_id': inscription,
      'matiere_id': matiere,
      'mois': 10,
      'etat': 'saisie',
      'valeur': 1475,
      'modifie_le': '2025-10-02',
    });
    await v5.close();
  }

  setUp(() async {
    dossier = await Directory.systemTemp.createTemp('gesco_migration6_');
    chemin = p.join(dossier.path, 'gesco.db');
    await creerBaseV5();
  });

  tearDown(() async {
    if (dossier.existsSync()) await dossier.delete(recursive: true);
  });

  test('la base est mise à jour jusqu\'à la version courante, intacte', () async {
    final gdb = await GescoDatabase.ouvrir(fabrique: databaseFactoryFfi, chemin: chemin);
    expect(await gdb.version(), GescoDatabase.versionSchema);
    expect(await gdb.verifierIntegrite(), isEmpty);
    await gdb.fermer();
  });

  test('une copie de précaution de la base v5 est faite avant la mise à jour', () async {
    final gdb = await GescoDatabase.ouvrir(fabrique: databaseFactoryFfi, chemin: chemin);
    await gdb.fermer();
    final copies = Directory(p.join(dossier.path, 'sauvegardes'))
        .listSync()
        .whereType<File>()
        .where((f) => p.basename(f.path).startsWith('avant-mise-a-jour_v5-vers-v${GescoDatabase.versionSchema}_'))
        .toList();
    expect(copies, hasLength(1));
    final c = await databaseFactoryFfi.openDatabase(
      copies.single.path,
      options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
    );
    try {
      expect(await c.getVersion(), 5);
      expect((await c.query('etablissement')).single['nom'], 'Groupe Scolaire Nialy');
    } finally {
      await c.close();
    }
  });

  test('les données de l\'établissement et de l\'école sont conservées', () async {
    final gdb = await GescoDatabase.ouvrir(fabrique: databaseFactoryFfi, chemin: chemin);
    final e = await EtablissementDepot(gdb.db).lire();
    expect(e.nom, 'Groupe Scolaire Nialy');
    expect(e.adresse, 'Tombolia, Conakry');
    expect(e.telephone, '+224 622 00 00 00');
    expect(e.email, 'contact@nialy.example');
    expect(e.directeur, 'M. Camara');
    expect(e.devise, 'Travail - Justice - Solidarité');
    expect(e.logo, logo);
    expect((await gdb.db.query('annee_scolaire')).single['libelle'], '2025-2026');
    expect((await gdb.db.query('classe')).single['nom'], '9e A');
    expect((await gdb.db.query('matiere_classe')).single['coefficient'], 200);
    await gdb.fermer();
  });

  test('les nouveaux champs ont leur valeur par défaut', () async {
    final gdb = await GescoDatabase.ouvrir(fabrique: databaseFactoryFfi, chemin: chemin);
    final e = await EtablissementDepot(gdb.db).lire();
    expect(e.ministere, '');
    expect(e.ire, '');
    expect(e.depDce, '');
    expect(e.ville, '');
    expect(e.drapeau, isNull);
    expect(e.titreSignataire, 'Le Directeur Général');
    expect(e.couleurTableau, '#C2258F');
    await gdb.fermer();
  });

  test('enregistrer puis relire les nouveaux champs ; les anciens restent', () async {
    final gdb = await GescoDatabase.ouvrir(fabrique: databaseFactoryFfi, chemin: chemin);
    final depot = EtablissementDepot(gdb.db);
    final avant = await depot.lire();
    await depot.enregistrer(avant.copyWith(
      ministere: ' MEPU-A ',
      ire: 'CONAKRY',
      depDce: 'TOMBOLIA',
      ville: 'Conakry',
      drapeau: logo,
      titreSignataire: 'Le Directeur Général Adjoint',
      couleurTableau: '#1f3a68',
    ));
    await gdb.fermer();

    final rouvert = await GescoDatabase.ouvrir(fabrique: databaseFactoryFfi, chemin: chemin);
    final e = await EtablissementDepot(rouvert.db).lire();
    expect(e.ministere, 'MEPU-A');
    expect(e.ire, 'CONAKRY');
    expect(e.depDce, 'TOMBOLIA');
    expect(e.ville, 'Conakry');
    expect(e.drapeau, logo);
    expect(e.titreSignataire, 'Le Directeur Général Adjoint');
    expect(e.couleurTableau, '#1F3A68');
    expect(e.nom, 'Groupe Scolaire Nialy');
    expect(e.logo, logo);
    await rouvert.fermer();
  });

  test('titre et couleur vides : valeurs par défaut ; retirer le drapeau', () async {
    final gdb = await GescoDatabase.ouvrir(fabrique: databaseFactoryFfi, chemin: chemin);
    final depot = EtablissementDepot(gdb.db);
    final avant = await depot.lire();
    await depot.enregistrer(avant.copyWith(drapeau: logo, titreSignataire: 'Le Proviseur'));
    expect((await depot.lire()).drapeau, logo);
    await depot.enregistrer(
      avant.copyWith(supprimerDrapeau: true, titreSignataire: '  ', couleurTableau: ''),
    );
    final e = await depot.lire();
    expect(e.drapeau, isNull);
    expect(e.titreSignataire, 'Le Directeur Général');
    expect(e.couleurTableau, '#C2258F');
    await gdb.fermer();
  });

  test('couleur invalide : refusée avec un message clair, rien n\'est enregistré', () async {
    final gdb = await GescoDatabase.ouvrir(fabrique: databaseFactoryFfi, chemin: chemin);
    final depot = EtablissementDepot(gdb.db);
    final avant = await depot.lire();
    for (final mauvaise in ['rouge', '#12345', '#GGGGGG', 'C2258F']) {
      await expectLater(
        depot.enregistrer(avant.copyWith(ministere: 'X', couleurTableau: mauvaise)),
        throwsA(isA<ErreurGesco>().having((e) => e.message, 'message', contains('couleur'))),
        reason: mauvaise,
      );
    }
    expect((await depot.lire()).ministere, '');
    await gdb.fermer();
  });

  test('drapeau qui n\'est pas une image : refusé', () async {
    final gdb = await GescoDatabase.ouvrir(fabrique: databaseFactoryFfi, chemin: chemin);
    final depot = EtablissementDepot(gdb.db);
    final avant = await depot.lire();
    await expectLater(
      depot.enregistrer(avant.copyWith(drapeau: logo.sublist(0, 4))),
      throwsA(isA<ErreurGesco>()),
    );
    await gdb.fermer();
  });

  test('rouvrir la base ne refait pas la migration ; la migration se rejoue sans erreur',
      () async {
    var gdb = await GescoDatabase.ouvrir(fabrique: databaseFactoryFfi, chemin: chemin);
    await EtablissementDepot(gdb.db)
        .enregistrer((await EtablissementDepot(gdb.db).lire()).copyWith(ire: 'KINDIA'));
    // Rejouer la migration sur une base déjà à jour ne perd rien.
    await GescoDatabase.migrations[6]!(gdb.db);
    expect((await EtablissementDepot(gdb.db).lire()).ire, 'KINDIA');
    await gdb.fermer();
    gdb = await GescoDatabase.ouvrir(fabrique: databaseFactoryFfi, chemin: chemin);
    expect(await gdb.version(), GescoDatabase.versionSchema);
    expect((await EtablissementDepot(gdb.db).lire()).ire, 'KINDIA');
    await gdb.fermer();
  });

  group('historique des coefficients (base v5 migrée jusqu\'à la version courante)', () {
    test('la table est créée vide : les matières gardent leur coefficient toute l\'année',
        () async {
      final gdb = await GescoDatabase.ouvrir(fabrique: databaseFactoryFfi, chemin: chemin);
      expect(await gdb.db.query('matiere_coefficient_historique'), isEmpty);
      final classeId = (await gdb.db.query('classe')).single['id'] as int;
      final m = (await MatiereDepot(gdb.db).lister(classeId)).single;
      expect(m.coefficient, 200);
      expect(m.anciennes, isEmpty);
      for (final mois in [10, 11, 12, 1, 2, 3, 4, 5, 6]) {
        expect(m.coefficientAu(mois), 200, reason: 'mois $mois');
      }
      await gdb.fermer();
    });

    test('base v5 avec une note d\'octobre : après migration, un changement à partir de '
        'décembre garde octobre et novembre', () async {
      final gdb = await GescoDatabase.ouvrir(fabrique: databaseFactoryFfi, chemin: chemin);
      final classeId = (await gdb.db.query('classe')).single['id'] as int;
      final matiereId = (await gdb.db.query('matiere_classe')).single['id'] as int;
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
      expect((await rouvert.db.query('note')).single['valeur'], 1475,
          reason: 'la note saisie avant la migration est intacte');
      expect(await rouvert.verifierIntegrite(), isEmpty);
      await rouvert.fermer();
    });

    test('l\'historique survit à un nouveau passage de la migration', () async {
      final gdb = await GescoDatabase.ouvrir(fabrique: databaseFactoryFfi, chemin: chemin);
      final classeId = (await gdb.db.query('classe')).single['id'] as int;
      final matiereId = (await gdb.db.query('matiere_classe')).single['id'] as int;
      await MatiereDepot(gdb.db).modifier(matiereId, coefficient: 300, aPartirDuMois: 3);
      await GescoDatabase.migrations[7]!(gdb.db);
      final m = (await MatiereDepot(gdb.db).lister(classeId)).single;
      expect(m.anciennes, hasLength(1));
      expect(m.coefficientAu(2), 200);
      expect(m.coefficientAu(3), 300);
      await gdb.fermer();
    });

    test('un mois qui n\'est pas un mois scolaire est refusé par la base', () async {
      final gdb = await GescoDatabase.ouvrir(fabrique: databaseFactoryFfi, chemin: chemin);
      final matiereId = (await gdb.db.query('matiere_classe')).single['id'] as int;
      await expectLater(
        gdb.db.insert('matiere_coefficient_historique', {
          'matiere_id': matiereId,
          'jusqu_au_mois': 7,
          'coefficient': 100,
          'facultative': 0,
        }),
        throwsA(anything),
      );
      await gdb.fermer();
    });
  });

  test('une base neuve a le même schéma qu\'une base migrée', () async {
    final neuve = await GescoDatabase.ouvrir(
      fabrique: databaseFactoryFfi,
      chemin: inMemoryDatabasePath,
    );
    final migree = await GescoDatabase.ouvrir(fabrique: databaseFactoryFfi, chemin: chemin);
    Future<List<String>> colonnes(GescoDatabase g, String table) async => [
          for (final c in await g.db.rawQuery('PRAGMA table_info($table)'))
            '${c['name']}:${c['type']}:${c['notnull']}:${c['dflt_value']}',
        ];
    expect(await colonnes(migree, 'etablissement'), await colonnes(neuve, 'etablissement'));
    expect(await colonnes(migree, 'matiere_coefficient_historique'),
        await colonnes(neuve, 'matiere_coefficient_historique'));
    expect(await colonnes(neuve, 'matiere_coefficient_historique'), isNotEmpty);
    await neuve.fermer();
    await migree.fermer();
  });
}
