import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gesco/data/controle.dart';
import 'package:gesco/data/depots/annee_depot.dart';
import 'package:gesco/data/depots/calendrier_depot.dart';
import 'package:gesco/data/depots/journal_depot.dart';
import 'package:gesco/data/erreurs.dart';
import 'package:gesco/data/gesco_database.dart';
import 'package:gesco/domain/calendrier.dart';
import 'package:gesco/domain/formules_calcul.dart';
import 'package:gesco/domain/niveaux.dart';
import 'package:gesco/domain/permissions.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Formules de calcul de l'administrateur : enregistrement avec le calendrier
/// d'une année et d'un cycle, validation avant enregistrement, verrou d'une
/// année archivée, journal, recopie d'une année à l'autre.
Matcher erreurContenant(String texte) => throwsA(
      isA<ErreurGesco>().having((e) => e.message, 'message', contains(texte)),
    );

class _AucuneAutorisation implements Autorisations {
  const _AucuneAutorisation();

  @override
  bool peut(Permission p) => false;

  @override
  bool get aUtilisateur => true;

  @override
  int? get enseignantLimite => null;
}

FormulesCalcul modele(Calendrier c, String cle) =>
    FormulesCalcul.depuisModele(cle, c.periodesFormules, prefixe: c.prefixePeriode)!;

void main() {
  sqfliteFfiInit();

  final college = Calendrier.semestresCompo;
  final primaire = Calendrier.compositions;

  late GescoDatabase gdb;
  late Database db;
  late AnneeDepot annees;
  late CalendrierDepot calendriers;
  late int a1;

  setUp(() async {
    gdb = await GescoDatabase.ouvrir(
      fabrique: databaseFactoryFfi,
      chemin: inMemoryDatabasePath,
    );
    db = gdb.db;
    annees = AnneeDepot(db);
    calendriers = CalendrierDepot(db);
    a1 = (await annees.creer('2026-2027')).id;
  });

  tearDown(() async => gdb.fermer());

  group('enregistrement', () {
    test('les formules d\'un cycle sont enregistrées avec son calendrier puis relues', () async {
      final avec = college.copyWith(formules: modele(college, 'formule_b'));
      await calendriers.enregistrer(a1, avec, cycle: Cycle.college);
      final lu = await calendriers.lire(a1, cycle: Cycle.college);
      expect(lu, avec);
      expect(lu.formules, isNotNull);
      expect(lu.formules!.periodes['t1'], '(2 * janvier + octobre + novembre + décembre) / 5');
      expect(lu.formules!.periodes['t2'], '(2 * juin + février + mars + avril + mai) / 6');
      expect(lu.formules!.annee, '(S1 + S2) / 2');
      expect(lu.formules!.modele, 'Semestre avec composition : formule B');
    });

    test('un cycle ne change pas les formules d\'un autre cycle', () async {
      await calendriers.enregistrer(
        a1,
        college.copyWith(formules: modele(college, 'formule_c')),
        cycle: Cycle.college,
      );
      final lyc = await calendriers.lire(a1, cycle: Cycle.lycee);
      final prim = await calendriers.lire(a1, cycle: Cycle.primaire);
      expect(lyc.formules, isNull);
      expect(prim, primaire);
      expect(prim.formules, isNull);
      // Le primaire peut avoir les siennes, sans effet sur le collège.
      await calendriers.enregistrer(
        a1,
        primaire.copyWith(formules: modele(primaire, 'moyenne_mois')),
        cycle: Cycle.primaire,
      );
      expect((await calendriers.lire(a1, cycle: Cycle.college)).formules!.modele,
          'Semestre avec composition : formule C');
      expect((await calendriers.lire(a1, cycle: Cycle.primaire)).formules!.modele,
          'Moyenne des mois');
    });

    test('le calendrier général peut aussi avoir des formules', () async {
      final tri = Calendrier.trimestres;
      final avec = tri.copyWith(formules: modele(tri, 'moyenne_mois'));
      await calendriers.enregistrer(a1, avec);
      expect(await calendriers.lire(a1), avec);
      expect((await calendriers.lire(a1, cycle: Cycle.college)).formules, isNull);
    });

    test('sans formules, le calendrier s\'écrit comme avant et se relit sans formules', () async {
      await calendriers.enregistrer(a1, college, cycle: Cycle.college);
      final lignes = await db.query('config_calendrier_cycle');
      expect(lignes.single['json'] as String, isNot(contains('formules')));
      final lu = await calendriers.lire(a1, cycle: Cycle.college);
      expect(lu.formules, isNull);
      expect(lu, college);
    });

    test('retirer les formules revient au modèle GESCO du cycle', () async {
      await calendriers.enregistrer(
        a1,
        college.copyWith(formules: modele(college, 'formule_c')),
        cycle: Cycle.college,
      );
      await calendriers.enregistrer(
        a1,
        (await calendriers.lire(a1, cycle: Cycle.college)).copyWith(sansFormules: true),
        cycle: Cycle.college,
      );
      final lu = await calendriers.lire(a1, cycle: Cycle.college);
      expect(lu.formules, isNull);
      expect(lu, college);
    });

    test('un calendrier enregistré avec des formules illisibles est signalé', () async {
      final json = jsonDecode(college.toJsonString()) as Map<String, dynamic>;
      json['formules'] = {'periodes': 3, 'annee': 'S1'};
      await db.insert('config_calendrier_cycle', {
        'annee_id': a1,
        'cycle': 'college',
        'json': jsonEncode(json),
      });
      await expectLater(
        calendriers.lire(a1, cycle: Cycle.college),
        erreurContenant('illisible'),
      );
    });

    test('des formules enregistrées qui ne passent plus la validation sont signalées', () async {
      final json = jsonDecode(college.toJsonString()) as Map<String, dynamic>;
      json['formules'] = {
        'periodes': {'t1': 'juin', 't2': 'juin'},
        'annee': 'S1',
      };
      await db.insert('config_calendrier_cycle', {
        'annee_id': a1,
        'cycle': 'college',
        'json': jsonEncode(json),
      });
      await expectLater(
        calendriers.lire(a1, cycle: Cycle.college),
        erreurContenant('illisible'),
      );
    });
  });

  group('validation avant enregistrement', () {
    Future<void> refuse(
      Calendrier calendrier,
      String message,
    ) async {
      await expectLater(
        calendriers.enregistrer(a1, calendrier, cycle: Cycle.college),
        erreurContenant(message),
      );
      expect(await db.query('config_calendrier_cycle'), isEmpty);
    }

    FormulesCalcul avec({String? t1, String? t2, String? annee}) =>
        modele(college, 'formule_a').copyWith(
          periodes: {
            't1': t1 ?? '(2 * janvier + arrondi(moy(octobre; novembre; décembre))) / 3',
            't2': t2 ?? '(2 * juin + arrondi(moy(février; mars; avril; mai))) / 3',
          },
          annee: annee,
        );

    test('parenthèse oubliée : le message dit où et quoi', () async {
      await refuse(
        college.copyWith(formules: avec(t1: '(2 * janvier + octobre')),
        'Formule de « Semestre 1 » : ',
      );
      await refuse(
        college.copyWith(formules: avec(t1: '(2 * janvier + octobre')),
        'parenthèse fermante',
      );
    });

    test('mois qui n\'appartient pas à la période', () async {
      await refuse(
        college.copyWith(formules: avec(t1: 'juin')),
        '« juin » n\'appartient pas à cette période',
      );
    });

    test('nom inconnu', () async {
      await refuse(
        college.copyWith(formules: avec(t2: 'moy(février; marss)')),
        '« marss » n\'est pas un mois',
      );
    });

    test('formule vide', () async {
      await refuse(
        college.copyWith(formules: avec(t2: '   ')),
        'Formule de « Semestre 2 » : elle est vide.',
      );
    });

    test('formule de l\'année : période inexistante', () async {
      await refuse(
        college.copyWith(formules: avec(annee: '(S1 + S3) / 2')),
        'Formule de l\'année : « s3 » n\'est pas une période de ce cycle',
      );
    });

    test('moyenne qui pourrait être négative', () async {
      await refuse(
        college.copyWith(formules: avec(t1: 'octobre - novembre')),
        'elle peut donner une moyenne négative',
      );
    });

    test('formule enregistrée pour une période qui n\'existe pas', () async {
      final f = modele(college, 'formule_a');
      await refuse(
        college.copyWith(
          formules: f.copyWith(periodes: {...f.periodes, 't9': 'octobre'}),
        ),
        'Formule enregistrée pour « t9 »',
      );
    });

    test('plusieurs erreurs sont toutes indiquées', () async {
      await expectLater(
        calendriers.enregistrer(
          a1,
          college.copyWith(formules: avec(t1: 'juin', t2: '   ', annee: '(S1 +')),
          cycle: Cycle.college,
        ),
        throwsA(isA<ErreurGesco>().having(
          (e) => e.message,
          'message',
          allOf(
            contains('Semestre 1'),
            contains('Semestre 2'),
            contains('Formule de l\'année'),
          ),
        )),
      );
    });

    test('des formules correctes sont acceptées', () async {
      await calendriers.enregistrer(
        a1,
        college.copyWith(formules: avec(annee: '(S1 + 2 * S2) / 3')),
        cycle: Cycle.college,
      );
      expect(
        (await calendriers.lire(a1, cycle: Cycle.college)).formules!.annee,
        '(S1 + 2 * S2) / 3',
      );
    });
  });

  group('année archivée', () {
    late int a2;

    setUp(() async {
      // L'année active ne peut pas être archivée : la nouvelle année prend sa place.
      a2 = (await annees.creer('2027-2028', activer: true)).id;
    });

    const verrou =
        'Cette année scolaire est archivée : ses formules de calcul ne peuvent plus être modifiées.';

    test('on ne peut plus activer des formules', () async {
      await annees.archiver(a1);
      await expectLater(
        calendriers.enregistrer(
          a1,
          college.copyWith(formules: modele(college, 'formule_a')),
          cycle: Cycle.college,
        ),
        erreurContenant(verrou),
      );
      expect((await calendriers.lire(a1, cycle: Cycle.college)).formules, isNull);
      expect(await db.query('config_calendrier_cycle', where: 'annee_id = ?', whereArgs: [a1]),
          isEmpty);
    });

    test('on ne peut plus ni les modifier, ni les retirer, ni réinitialiser', () async {
      final avant = college.copyWith(formules: modele(college, 'formule_a'));
      await calendriers.enregistrer(a1, avant, cycle: Cycle.college);
      await annees.archiver(a1);

      await expectLater(
        calendriers.enregistrer(
          a1,
          college.copyWith(formules: modele(college, 'formule_c')),
          cycle: Cycle.college,
        ),
        erreurContenant(verrou),
      );
      await expectLater(
        calendriers.enregistrer(a1, college, cycle: Cycle.college),
        erreurContenant(verrou),
      );
      await expectLater(
        calendriers.reinitialiser(a1, cycle: Cycle.college),
        erreurContenant(verrou),
      );
      expect(await calendriers.lire(a1, cycle: Cycle.college), avant);
    });

    test('le message dit comment rouvrir l\'année', () async {
      await calendriers.enregistrer(
        a1,
        college.copyWith(formules: modele(college, 'formule_a')),
        cycle: Cycle.college,
      );
      await annees.archiver(a1);
      await expectLater(
        calendriers.reinitialiser(a1, cycle: Cycle.college),
        erreurContenant('Rouvrez l\'année (Paramètres > Années scolaires)'),
      );
    });

    test('enregistrer les mêmes formules reste possible', () async {
      final avant = college.copyWith(formules: modele(college, 'formule_a'));
      await calendriers.enregistrer(a1, avant, cycle: Cycle.college);
      await annees.archiver(a1);
      await calendriers.enregistrer(
        a1,
        avant.copyWith(moyenneMensuelle: false),
        cycle: Cycle.college,
      );
      final lu = await calendriers.lire(a1, cycle: Cycle.college);
      expect(lu.formules, avant.formules);
      expect(lu.moyenneMensuelle, isFalse);
    });

    test('un cycle sans formules reste modifiable dans une année archivée', () async {
      await annees.archiver(a1);
      await calendriers.enregistrer(a1, college.copyWith(moyenneMensuelle: false),
          cycle: Cycle.college);
      expect((await calendriers.lire(a1, cycle: Cycle.college)).moyenneMensuelle, isFalse);
    });

    test('rouvrir l\'année rend les formules modifiables', () async {
      await calendriers.enregistrer(
        a1,
        college.copyWith(formules: modele(college, 'formule_a')),
        cycle: Cycle.college,
      );
      await annees.archiver(a1);
      await annees.archiver(a1, archivee: false);
      await calendriers.enregistrer(
        a1,
        college.copyWith(formules: modele(college, 'formule_b')),
        cycle: Cycle.college,
      );
      expect((await calendriers.lire(a1, cycle: Cycle.college)).formules!.modele,
          'Semestre avec composition : formule B');
    });

    test('l\'année suivante garde ses propres formules', () async {
      await calendriers.enregistrer(
        a1,
        college.copyWith(formules: modele(college, 'formule_a')),
        cycle: Cycle.college,
      );
      await annees.archiver(a1);
      await calendriers.enregistrer(
        a2,
        college.copyWith(formules: modele(college, 'formule_c')),
        cycle: Cycle.college,
      );
      expect((await calendriers.lire(a1, cycle: Cycle.college)).formules!.modele,
          'Semestre avec composition : formule A');
      expect((await calendriers.lire(a2, cycle: Cycle.college)).formules!.modele,
          'Semestre avec composition : formule C');
    });
  });

  group('recopie d\'une année à l\'autre', () {
    test('la nouvelle année repart des formules de l\'ancienne, puis elles sont indépendantes',
        () async {
      final f = modele(college, 'formule_b');
      await calendriers.enregistrer(a1, college.copyWith(formules: f), cycle: Cycle.college);
      final a2 = await annees.creer('2027-2028', copierDepuisAnneeId: a1);
      expect((await calendriers.lire(a2.id, cycle: Cycle.college)).formules, f);

      await calendriers.enregistrer(
        a2.id,
        college.copyWith(formules: modele(college, 'formule_c')),
        cycle: Cycle.college,
      );
      expect((await calendriers.lire(a1, cycle: Cycle.college)).formules, f);
    });

    test('sans copie, la nouvelle année suit le modèle GESCO', () async {
      await calendriers.enregistrer(
        a1,
        college.copyWith(formules: modele(college, 'formule_b')),
        cycle: Cycle.college,
      );
      final a2 = await annees.creer('2027-2028');
      expect((await calendriers.lire(a2.id, cycle: Cycle.college)).formules, isNull);
    });
  });

  group('droits et journal', () {
    test('sans la permission de gérer les paramètres, rien n\'est enregistré', () async {
      final refuse = CalendrierDepot(
        db,
        controle: const Controle(autorisations: _AucuneAutorisation()),
      );
      await expectLater(
        refuse.enregistrer(
          a1,
          college.copyWith(formules: modele(college, 'formule_a')),
          cycle: Cycle.college,
        ),
        erreurContenant('modifier les périodes'),
      );
      expect(await db.query('config_calendrier_cycle'), isEmpty);
    });

    test('activation, modification et retrait sont inscrits au journal', () async {
      final journalise = CalendrierDepot(
        db,
        controle: Controle(journal: JournalDepot(db)),
      );
      await journalise.enregistrer(
        a1,
        college.copyWith(formules: modele(college, 'formule_a')),
        cycle: Cycle.college,
      );
      await journalise.enregistrer(
        a1,
        college.copyWith(formules: modele(college, 'formule_b')),
        cycle: Cycle.college,
      );
      // Mêmes formules : rien à signaler sur les formules.
      await journalise.enregistrer(
        a1,
        college.copyWith(formules: modele(college, 'formule_b'), moyenneMensuelle: false),
        cycle: Cycle.college,
      );
      await journalise.enregistrer(a1, college, cycle: Cycle.college);

      final lignes = await db.query('journal', where: "entite = 'calendrier'", orderBy: 'id');
      expect(
        [for (final l in lignes) l['details']],
        [
          'Collège : formules de calcul activées',
          'Collège : formules de calcul modifiées',
          'Collège',
          'Collège : formules de calcul retirées (modèle GESCO)',
        ],
      );
      expect(lignes.first['action'], 'modification');
      expect(lignes.first['entite_id'], a1);
    });
  });
}
