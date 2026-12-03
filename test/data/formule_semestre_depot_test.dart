import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gesco/app/services.dart';
import 'package:gesco/app/session.dart';
import 'package:gesco/data/controle.dart';
import 'package:gesco/data/depots/config_resultats_depot.dart';
import 'package:gesco/data/depots/journal_depot.dart';
import 'package:gesco/data/erreurs.dart';
import 'package:gesco/data/gesco_database.dart';
import 'package:gesco/domain/modeles.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Matcher refus(String texte) =>
    throwsA(isA<ErreurGesco>().having((e) => e.message, 'message', contains(texte)));

/// La formule du semestre est un réglage de l'année scolaire, enregistré avec
/// les seuils : pas de migration, les années existantes se lisent en formule A,
/// une nouvelle année repart de A et une année archivée n'est jamais modifiée.
void main() {
  sqfliteFfiInit();

  late GescoDatabase gdb;
  late Services s;

  ConfigResultats avec(FormuleSemestre f) =>
      ConfigResultats.defaut.avecRegles(formuleSemestre: f);

  setUp(() async {
    gdb = await GescoDatabase.ouvrir(
      fabrique: databaseFactoryFfi,
      chemin: inMemoryDatabasePath,
    );
    s = Services(gdb, session: Session.sansControle(), iterations: 2);
  });

  tearDown(() async => gdb.fermer());

  test('une nouvelle année est en formule A', () async {
    final annee = await s.annees.creer('2026-2027', activer: true);
    final config = await s.configs.lire(annee.id);
    expect(config.formuleSemestre, FormuleSemestre.a);
    final lignes = await gdb.db.query(
      'config_resultats',
      where: 'annee_id = ?',
      whereArgs: [annee.id],
    );
    final json = jsonDecode(lignes.single['json'] as String) as Map<String, dynamic>;
    expect(json['formuleSemestre'], 'A');
  });

  test('sans ligne de configuration, la lecture donne les valeurs par défaut (formule A)',
      () async {
    final annee = await s.annees.creer('2026-2027', activer: true);
    await gdb.db.delete('config_resultats', where: 'annee_id = ?', whereArgs: [annee.id]);
    final config = await s.configs.lire(annee.id);
    expect(config.formuleSemestre, FormuleSemestre.a);
    expect(config.seuilAdmission, ConfigResultats.defaut.seuilAdmission);
  });

  test('la formule est propre à chaque année scolaire', () async {
    final a1 = await s.annees.creer('2026-2027', activer: true);
    final a2 = await s.annees.creer('2027-2028');
    await s.configs.enregistrer(a1.id, avec(FormuleSemestre.b));
    expect((await s.configs.lire(a1.id)).formuleSemestre, FormuleSemestre.b);
    expect((await s.configs.lire(a2.id)).formuleSemestre, FormuleSemestre.a);
    await s.configs.enregistrer(a2.id, avec(FormuleSemestre.c));
    expect((await s.configs.lire(a1.id)).formuleSemestre, FormuleSemestre.b);
    expect((await s.configs.lire(a2.id)).formuleSemestre, FormuleSemestre.c);
  });

  test('une configuration enregistrée avant ce réglage se relit en formule A, seuils intacts',
      () async {
    final annee = await s.annees.creer('2026-2027', activer: true);
    final ancien = Map<String, Object?>.of(
      ConfigResultats.defaut.avecRegles(absenceEgaleZero: true).toJson(),
    )..remove('formuleSemestre');
    await gdb.db.insert(
      'config_resultats',
      {
        'annee_id': annee.id,
        'json': jsonEncode({...ancien, 'seuilAdmission': 900}),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    final config = await s.configs.lire(annee.id);
    expect(config.formuleSemestre, FormuleSemestre.a);
    expect(config.seuilAdmission, 900);
    expect(config.absenceEgaleZero, isTrue);
  });

  test('une nouvelle année copiée depuis une autre garde les seuils mais repart de la formule A',
      () async {
    final a1 = await s.annees.creer('2026-2027', activer: true);
    final perso = ConfigResultats(
      seuilAdmission: 900,
      seuilBon: 1400,
      mentions: const [Palier(1400, 'Bien')],
      decisionsPeriode: const [Palier(0, 'Non'), Palier(900, 'Oui')],
      decisionsAnnee: const [Palier(0, 'Redouble'), Palier(900, 'Passe')],
      formuleSemestre: FormuleSemestre.c,
    );
    await s.configs.enregistrer(a1.id, perso);

    final a2 = await s.annees.creer('2027-2028', copierDepuisAnneeId: a1.id);
    final copie = await s.configs.lire(a2.id);
    expect(copie.seuilAdmission, 900);
    expect(copie.mentions.map((p) => p.libelle), ['Bien']);
    expect(copie.formuleSemestre, FormuleSemestre.a);
    // L'année d'origine n'a pas bougé.
    expect((await s.configs.lire(a1.id)).formuleSemestre, FormuleSemestre.c);

    // Sans copie : valeurs par défaut, donc formule A.
    final a3 = await s.annees.creer('2028-2029');
    expect((await s.configs.lire(a3.id)).formuleSemestre, FormuleSemestre.a);
  });

  group('année archivée', () {
    late int archivee;
    late int courante;

    setUp(() async {
      archivee = (await s.annees.creer('2026-2027', activer: true)).id;
      await s.configs.enregistrer(archivee, avec(FormuleSemestre.b));
      courante = (await s.annees.creer('2027-2028', activer: true)).id;
      await s.annees.archiver(archivee);
    });

    test('la formule d\'une année archivée ne peut pas être changée', () async {
      await expectLater(
        s.configs.enregistrer(archivee, avec(FormuleSemestre.c)),
        refus('archivée'),
      );
      expect((await s.configs.lire(archivee)).formuleSemestre, FormuleSemestre.b);
    });

    test('ses seuils et ses règles non plus : l\'année n\'est jamais modifiée', () async {
      final modifiee = avec(FormuleSemestre.b).avecRegles(absenceEgaleZero: true);
      await expectLater(s.configs.enregistrer(archivee, modifiee), refus('archivée'));
      final relue = await s.configs.lire(archivee);
      expect(relue.absenceEgaleZero, isFalse);
      expect(relue.formuleSemestre, FormuleSemestre.b);
    });

    test('l\'année courante reste modifiable', () async {
      await s.configs.enregistrer(courante, avec(FormuleSemestre.c));
      expect((await s.configs.lire(courante)).formuleSemestre, FormuleSemestre.c);
    });

    test('une fois l\'année rouverte, la formule peut de nouveau être changée', () async {
      await s.annees.archiver(archivee, archivee: false);
      await s.configs.enregistrer(archivee, avec(FormuleSemestre.c));
      expect((await s.configs.lire(archivee)).formuleSemestre, FormuleSemestre.c);
    });
  });

  group('journal', () {
    late ConfigResultatsDepot avecJournal;
    late int annee;

    setUp(() async {
      annee = (await s.annees.creer('2026-2027', activer: true)).id;
      avecJournal = ConfigResultatsDepot(gdb.db, controle: Controle(journal: JournalDepot(gdb.db)));
    });

    Future<List<Map<String, Object?>>> lignes() =>
        gdb.db.query('journal', where: "entite = 'seuils'", orderBy: 'id');

    test('un changement de formule est inscrit avec l\'ancienne et la nouvelle', () async {
      await avecJournal.enregistrer(annee, avec(FormuleSemestre.b));
      await avecJournal.enregistrer(annee, avec(FormuleSemestre.c));
      final l = await lignes();
      expect([for (final x in l) x['details']], [
        'formule du semestre : A → B',
        'formule du semestre : B → C',
      ]);
      expect(l.first['entite_id'], annee);
    });

    test('une modification des seuils sans changer la formule n\'écrit rien de plus', () async {
      await avecJournal.enregistrer(annee, avec(FormuleSemestre.b));
      await avecJournal.enregistrer(
        annee,
        avec(FormuleSemestre.b).avecRegles(exigerPeriodeComplete: true),
      );
      final l = await lignes();
      expect(l.length, 2);
      expect(l.last['details'], '');
    });
  });
}
