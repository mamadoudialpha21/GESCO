import 'package:flutter_test/flutter_test.dart';
import 'package:gesco/app/appreciations_classe.dart';
import 'package:gesco/app/calcul_classe.dart';
import 'package:gesco/app/construire_bulletins.dart';
import 'package:gesco/app/services.dart';
import 'package:gesco/app/session.dart';
import 'package:gesco/data/gesco_database.dart';
import 'package:gesco/data/modeles_donnees.dart';
import 'package:gesco/documents/modele_bulletin.dart';
import 'package:gesco/domain/calendrier.dart';
import 'package:gesco/domain/modeles.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// La formule du semestre, de la base de données jusqu'au bulletin.
///
/// Classe 8e A (collège : semestres avec compositions), une matière (Maths) :
/// la moyenne d'un mois est la note. Notes de l'année :
///
///   FORT   octobre 14,00 ; novembre 15,33 ; décembre 16,00 ; janvier (compo 1) 18,00
///   FAIBLE octobre, novembre, décembre et janvier : 10,00
///
/// Semestre 1 (calculé à la main, voir aussi test/domain/formule_semestre_test.dart) :
///   FORT   A = (2 x 18 + 15,11) / 3 = 17,04   B = (36 + 45,33) / 5 = 16,27   C = 81,33 / 3 = 27,11
///   FAIBLE A = (2 x 10 + 10) / 3 = 10,00      B = (20 + 30) / 5 = 10,00      C = 50 / 3 = 16,67
/// Moyenne de la classe : A (17,04 + 10,00) / 2 = 13,52 ; C (27,11 + 16,67) / 2 = 21,89.
/// Le semestre 2 est vide : l'année vaut le semestre 1.
///
/// Classe 3e A (primaire) : Maths 12,00 en décembre et 16,00 en mars ; l'année
/// vaut (12 + 16) / 2 = 14,00, quelle que soit la formule du semestre.
void main() {
  sqfliteFfiInit();

  late GescoDatabase gdb;
  late Services s;
  late int annee;
  late int inscriptionFort;
  late int inscriptionFaible;

  const etablissement = Etablissement(nom: 'École');

  setUp(() async {
    gdb = await GescoDatabase.ouvrir(
      fabrique: databaseFactoryFfi,
      chemin: inMemoryDatabasePath,
    );
    s = Services(gdb, session: Session.sansControle(), iterations: 2);
    annee = (await s.annees.creer('2026-2027', activer: true)).id;

    final college = await s.classes.creer(anneeId: annee, nom: '8e A', niveauCode: 8);
    final maths = await s.matieres.ajouter(classeId: college.id, nom: 'Maths', coefficient: 200);
    inscriptionFort = await s.eleves.inscrire(
      Eleve(matricule: '2026-0001', nom: 'BARRY', prenom: 'Oumou', sexe: 'F'),
      anneeId: annee,
      classeId: college.id,
    );
    inscriptionFaible = await s.eleves.inscrire(
      Eleve(matricule: '2026-0002', nom: 'DIALLO', prenom: 'Mamadou', sexe: 'M'),
      anneeId: annee,
      classeId: college.id,
    );
    Future<void> note(int insc, int mois, int centiemes) => s.notes.enregistrer(
          inscriptionId: insc,
          matiereId: maths.id,
          mois: mois,
          saisie: Saisie.valeur(centiemes),
        );
    for (final (mois, v) in [(10, 1400), (11, 1533), (12, 1600), (1, 1800)]) {
      await note(inscriptionFort, mois, v);
    }
    for (final mois in [10, 11, 12, 1]) {
      await note(inscriptionFaible, mois, 1000);
    }

    final primaire = await s.classes.creer(anneeId: annee, nom: '3e A', niveauCode: 3);
    final mathsP = await s.matieres.ajouter(classeId: primaire.id, nom: 'Maths', coefficient: 200);
    final inscP = await s.eleves.inscrire(
      Eleve(matricule: '2026-0003', nom: 'CAMARA', prenom: 'Fanta', sexe: 'F'),
      anneeId: annee,
      classeId: primaire.id,
    );
    for (final (mois, v) in [(12, 1200), (3, 1600)]) {
      await s.notes.enregistrer(
        inscriptionId: inscP,
        matiereId: mathsP.id,
        mois: mois,
        saisie: Saisie.valeur(v),
      );
    }
  });

  tearDown(() async => gdb.fermer());

  /// Enregistre la formule de l'année puis recharge toutes les classes.
  Future<Map<String, CalculClasse>> charger(FormuleSemestre f) async {
    await s.configs.enregistrer(
      annee,
      ConfigResultats.defaut.avecRegles(formuleSemestre: f),
    );
    final calculs = await chargerToutesLesClasses(s, annee);
    return {for (final c in calculs) c.classe.classe.nom: c};
  }

  Portee semestre1(CalculClasse c) => Portee.periode(c.calendrier.periodes.first);

  Map<int, int?> moyennes(CalculClasse c, Portee p) =>
      {for (final r in c.resultats(p)) r.inscriptionId: r.moyenne};

  group('moyennes lues depuis la base', () {
    test('formule A (par défaut) : 17,04 et 10,00', () async {
      final c = (await charger(FormuleSemestre.a))['8e A']!;
      expect(moyennes(c, semestre1(c)), {inscriptionFort: 1704, inscriptionFaible: 1000});
    });

    test('formule B : 16,27 et 10,00', () async {
      final c = (await charger(FormuleSemestre.b))['8e A']!;
      expect(moyennes(c, semestre1(c)), {inscriptionFort: 1627, inscriptionFaible: 1000});
    });

    test('formule C : 27,11 et 16,67, sans troncature', () async {
      final c = (await charger(FormuleSemestre.c))['8e A']!;
      expect(moyennes(c, semestre1(c)), {inscriptionFort: 2711, inscriptionFaible: 1667});
    });

    test('l\'année suit la formule : le semestre 1 seul fait l\'année', () async {
      for (final (f, fort, faible) in [
        (FormuleSemestre.a, 1704, 1000),
        (FormuleSemestre.b, 1627, 1000),
        (FormuleSemestre.c, 2711, 1667),
      ]) {
        final c = (await charger(f))['8e A']!;
        expect(moyennes(c, const Portee.annee()), {inscriptionFort: fort, inscriptionFaible: faible},
            reason: f.code);
      }
    });

    test('sans rien enregistrer, une année existante est en formule A', () async {
      final calculs = await chargerToutesLesClasses(s, annee);
      final c = calculs.firstWhere((x) => x.classe.classe.nom == '8e A');
      expect(c.config.formuleSemestre, FormuleSemestre.a);
      expect(moyennes(c, semestre1(c))[inscriptionFort], 1704);
    });

    test('le primaire n\'est pas concerné : année = (12 + 16) / 2 = 14,00 avec les trois formules',
        () async {
      for (final f in FormuleSemestre.values) {
        final c = (await charger(f))['3e A']!;
        expect(c.resultats(const Portee.annee()).single.moyenne, 1400, reason: f.code);
        expect(c.echelleDepassable(const Portee.annee()), isFalse, reason: f.code);
      }
    });
  });

  group('échelle et statistiques', () {
    test('formules A et B : tout est sur 20, admis et taux calculés', () async {
      for (final f in [FormuleSemestre.a, FormuleSemestre.b]) {
        final c = (await charger(f))['8e A']!;
        final p = semestre1(c);
        expect(c.echelleDepassable(p), isFalse, reason: f.code);
        final st = c.stats(p);
        expect(st.seuilsApplicables, isTrue);
        expect(st.admis, 2, reason: 'les deux sont à 10,00 ou plus');
        expect(st.nonAdmis, 0);
        expect(st.tauxReussiteCentiemes, 10000);
      }
    });

    test('moyenne de la classe au semestre 1 : A 13,52 ; B 13,14', () async {
      // A : (17,04 + 10,00) / 2 = 13,52. B : (16,27 + 10,00) / 2 = 13,135 -> 13,14.
      final a = (await charger(FormuleSemestre.a))['8e A']!;
      expect(a.stats(semestre1(a)).moyenneClasse, 1352);
      final b = (await charger(FormuleSemestre.b))['8e A']!;
      expect(b.stats(semestre1(b)).moyenneClasse, 1314);
    });

    test('formule C : le semestre et l\'année dépassent 20, les mois non', () async {
      final c = (await charger(FormuleSemestre.c))['8e A']!;
      expect(c.echelleDepassable(semestre1(c)), isTrue);
      expect(c.echelleDepassable(const Portee.annee()), isTrue);
      expect(c.echelleDepassable(Portee.mois(11)), isFalse);
    });

    test('formule C : pas d\'admis ni de taux, la moyenne de classe n\'est pas tronquée', () async {
      final c = (await charger(FormuleSemestre.c))['8e A']!;
      final st = c.stats(semestre1(c));
      expect(st.seuilsApplicables, isFalse);
      expect(st.evalues, 2);
      expect(st.meilleureMoyenne, 2711);
      expect(st.plusFaibleMoyenne, 1667);
      // (27,11 + 16,67) / 2 = 21,89
      expect(st.moyenneClasse, 2189);
      expect(st.admis, 0);
      expect(st.nonAdmis, 0);
      expect(st.tauxReussiteCentiemes, isNull);
    });

    test('formule C : les statistiques d\'un mois restent celles d\'une moyenne sur 20', () async {
      final c = (await charger(FormuleSemestre.c))['8e A']!;
      final st = c.stats(Portee.mois(11));
      // Novembre : 15,33 et 10,00 ; (15,33 + 10,00) / 2 = 12,665 -> 12,67.
      expect(st.seuilsApplicables, isTrue);
      expect(st.admis, 2);
      expect(st.moyenneClasse, 1267);
    });
  });

  group('classement', () {
    test('formule A : mention et décision', () async {
      final c = (await charger(FormuleSemestre.a))['8e A']!;
      final lignes = lignesClassement(c, semestre1(c));
      expect([for (final l in lignes) l.mention], ['Très bien', 'Passable']);
      expect([for (final l in lignes) l.decision], ['Admis(e)', 'Admis(e)']);
    });

    test('formule C : rang conservé, mention et décision vides, aussi par matière', () async {
      final c = (await charger(FormuleSemestre.c))['8e A']!;
      final p = semestre1(c);
      final lignes = lignesClassement(c, p);
      expect([for (final l in lignes) l.moyenne], [2711, 1667]);
      expect([for (final l in lignes) l.rang], [1, 2]);
      expect([for (final l in lignes) l.mention], ['', '']);
      expect([for (final l in lignes) l.decision], ['', '']);
      final maths = c.matieres.single.id;
      final parMatiere = lignesClassement(c, p, matiereId: maths);
      expect([for (final l in parMatiere) l.mention], ['', '']);
      expect([for (final l in parMatiere) l.rang], [1, 2]);
    });

    test('formule C : un mois garde mention et décision', () async {
      final c = (await charger(FormuleSemestre.c))['8e A']!;
      final lignes = lignesClassement(c, Portee.mois(11));
      expect(lignes.first.mention, 'Bien');
      expect(lignes.first.decision, isNotEmpty);
    });

    test('formule C : le primaire garde ses mentions', () async {
      final c = (await charger(FormuleSemestre.c))['3e A']!;
      final l = lignesClassement(c, const Portee.annee()).single;
      expect(l.moyenne, 1400);
      expect(l.mention, 'Bien');
      expect(l.decision, isNotEmpty);
    });
  });

  group('établissement', () {
    SyntheseEtablissement synthese(Map<String, CalculClasse> classes) =>
        synthetiserEtablissement(classes.values.toList(), config: classes.values.first.config);

    test('formule A : toutes les classes entrent dans les chiffres', () async {
      final sy = synthese(await charger(FormuleSemestre.a));
      expect(sy.classesHorsEchelle, isEmpty);
      // Années : FORT 17,04 ; FAIBLE 10,00 ; CAMARA 14,00 -> 41,04 / 3 = 13,68.
      expect(sy.nbEvalues, 3);
      expect(sy.nbAdmis, 3);
      expect(sy.tauxReussiteCentiemes, 10000);
      expect(sy.moyenneGenerale, 1368);
      expect(sy.meilleurs.first.moyenne, 1704);
    });

    test('formule C : la classe de collège est mise à part, le primaire compte seul', () async {
      final sy = synthese(await charger(FormuleSemestre.c));
      expect(sy.classesHorsEchelle, ['8e A']);
      expect(sy.nbEvalues, 1);
      expect(sy.nbAdmis, 1);
      expect(sy.tauxReussiteCentiemes, 10000);
      expect(sy.moyenneGenerale, 1400);
      expect([for (final m in sy.meilleurs) m.moyenne], [1400]);
      final college = sy.classes.firstWhere((c) => c.classe.classe.nom == '8e A');
      expect(college.horsEchelle, isTrue);
      expect(college.annee.seuilsApplicables, isFalse);
      expect(college.moyennesPeriodes.first, 2189);
      final prim = sy.classes.firstWhere((c) => c.classe.classe.nom == '3e A');
      expect(prim.horsEchelle, isFalse);
    });
  });

  group('appréciations automatiques', () {
    test('formule A : une appréciation par élève évalué', () async {
      final c = (await charger(FormuleSemestre.a))['8e A']!;
      final g = genererAppreciations(c, semestre1(c));
      expect(g.generales.keys.toSet(), {inscriptionFort, inscriptionFaible});
      expect(g.generales[inscriptionFort], contains('Très bons résultats'));
    });

    test('formule C : aucune appréciation automatique au semestre ni à l\'année', () async {
      final c = (await charger(FormuleSemestre.c))['8e A']!;
      for (final p in [semestre1(c), const Portee.annee()]) {
        final g = genererAppreciations(c, p);
        expect(g.generales, isEmpty);
        expect(g.matieres, isEmpty);
      }
    });

    test('formule C : les appréciations d\'un mois restent proposées', () async {
      final c = (await charger(FormuleSemestre.c))['8e A']!;
      final g = genererAppreciations(c, Portee.mois(11));
      expect(g.generales.keys.toSet(), {inscriptionFort, inscriptionFaible});
    });
  });

  group('bulletins', () {
    Bulletin bulletin(CalculClasse c, Portee p, TypeBulletin type, int inscription,
            {bool auto = false}) =>
        construireBulletins(
          calcul: c,
          portee: p,
          periodeLibelle: 'Période',
          type: type,
          etablissement: etablissement,
          anneeLibelle: '2026-2027',
          inscriptions: {inscription},
          appreciationsAuto: auto,
        ).single;

    test('formule A : « 17,04 / 20 », mention et décision', () async {
      final c = (await charger(FormuleSemestre.a))['8e A']!;
      final b = bulletin(c, semestre1(c), TypeBulletin.periodique, inscriptionFort);
      expect(b.horsEchelle, isFalse);
      expect(b.moyenne, 1704);
      expect(b.moyenneImprimee, '17,04 / 20');
      expect(b.mention, 'Très bien');
      expect(b.decision, 'Admis(e)');
    });

    test('formule B : « 16,27 / 20 »', () async {
      final c = (await charger(FormuleSemestre.b))['8e A']!;
      final b = bulletin(c, semestre1(c), TypeBulletin.periodique, inscriptionFort);
      expect(b.horsEchelle, isFalse);
      expect(b.moyenneImprimee, '16,27 / 20');
    });

    test('formule C : « 27,11 » sans « / 20 », rang conservé, ni mention ni décision', () async {
      final c = (await charger(FormuleSemestre.c))['8e A']!;
      final b = bulletin(c, semestre1(c), TypeBulletin.periodique, inscriptionFort, auto: true);
      expect(b.horsEchelle, isTrue);
      expect(b.moyenne, 2711);
      expect(b.moyenneImprimee, '27,11');
      expect(b.rang, 1);
      expect(b.effectif, 2);
      expect(b.mention, '');
      expect(b.decision, '');
      expect(b.appreciation, '', reason: 'pas d\'appréciation automatique hors échelle');
      expect(b.moyenneClasse, 2189);
      expect(b.meilleureMoyenne, 2711);
      expect(b.plusFaibleMoyenne, 1667);
      expect(Bulletin.noteHorsEchelle, contains('peut dépasser 20'));
      expect(Bulletin.noteHorsEchelle, contains('aucune mention ni décision'));
    });

    test('formule C : le bulletin annuel est aussi hors échelle, le mensuel non', () async {
      final c = (await charger(FormuleSemestre.c))['8e A']!;
      final annuel = bulletin(c, const Portee.annee(), TypeBulletin.annuel, inscriptionFort);
      expect(annuel.horsEchelle, isTrue);
      expect(annuel.moyenneImprimee, '27,11');
      expect(annuel.decision, '');
      final mensuel = bulletin(c, Portee.mois(11), TypeBulletin.mensuel, inscriptionFort);
      expect(mensuel.horsEchelle, isFalse);
      expect(mensuel.moyenneImprimee, '15,33 / 20');
      expect(mensuel.mention, 'Bien');
    });

    test('formule C : le bulletin du primaire n\'est pas touché', () async {
      final c = (await charger(FormuleSemestre.c))['3e A']!;
      final b = construireBulletins(
        calcul: c,
        portee: const Portee.annee(),
        periodeLibelle: 'Année entière',
        type: TypeBulletin.annuel,
        etablissement: etablissement,
        anneeLibelle: '2026-2027',
      ).single;
      expect(b.horsEchelle, isFalse);
      expect(b.moyenneImprimee, '14,00 / 20');
      expect(b.mention, 'Bien');
    });

    test('sans moyenne : texte vide', () {
      const b = Bulletin(
        type: TypeBulletin.mensuel,
        periodeLibelle: 'Novembre',
        anneeLibelle: '2026-2027',
        etablissementNom: 'École',
        classeNom: '8e A',
        eleveNom: 'BARRY',
        elevePrenom: 'Oumou',
        matricule: '1',
        sexe: 'F',
        lignes: [],
        effectif: 1,
      );
      expect(b.moyenneImprimee, '');
    });
  });
}
