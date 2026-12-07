import 'package:flutter_test/flutter_test.dart';
import 'package:gesco/app/calcul_classe.dart';
import 'package:gesco/app/construire_bulletins.dart';
import 'package:gesco/app/services.dart';
import 'package:gesco/app/session.dart';
import 'package:gesco/data/erreurs.dart';
import 'package:gesco/data/gesco_database.dart';
import 'package:gesco/data/modeles_donnees.dart';
import 'package:gesco/documents/modele_bulletin.dart';
import 'package:gesco/domain/calendrier.dart';
import 'package:gesco/domain/formules_calcul.dart';
import 'package:gesco/domain/modeles.dart';
import 'package:gesco/domain/niveaux.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Les formules de l'administrateur, de la base de données jusqu'au bulletin :
/// les calculs utilisent uniquement les formules configurées.
///
/// Mêmes élèves que `formule_semestre_calcul_test.dart`. Classe 8e A (collège),
/// une matière (Maths), la moyenne d'un mois est la note :
///
///   FORT   octobre 14,00 ; novembre 15,33 ; décembre 16,00 ; janvier (compo 1) 18,00
///   FAIBLE octobre, novembre, décembre et janvier : 10,00
///
/// Classe 3e A (primaire) : CAMARA, Maths 12,00 en décembre et 16,00 en mars,
/// rien en juin.
void main() {
  sqfliteFfiInit();

  late GescoDatabase gdb;
  late Services s;
  late int annee;
  late int fort;
  late int faible;
  late int camara;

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
    fort = await s.eleves.inscrire(
      Eleve(matricule: '2026-0001', nom: 'BARRY', prenom: 'Oumou', sexe: 'F'),
      anneeId: annee,
      classeId: college.id,
    );
    faible = await s.eleves.inscrire(
      Eleve(matricule: '2026-0002', nom: 'DIALLO', prenom: 'Mamadou', sexe: 'M'),
      anneeId: annee,
      classeId: college.id,
    );
    Future<void> note(int insc, int matiere, int mois, int centiemes) => s.notes.enregistrer(
          inscriptionId: insc,
          matiereId: matiere,
          mois: mois,
          saisie: Saisie.valeur(centiemes),
        );
    for (final (mois, v) in [(10, 1400), (11, 1533), (12, 1600), (1, 1800)]) {
      await note(fort, maths.id, mois, v);
    }
    for (final mois in [10, 11, 12, 1]) {
      await note(faible, maths.id, mois, 1000);
    }

    final primaire = await s.classes.creer(anneeId: annee, nom: '3e A', niveauCode: 3);
    final mathsP = await s.matieres.ajouter(classeId: primaire.id, nom: 'Maths', coefficient: 200);
    camara = await s.eleves.inscrire(
      Eleve(matricule: '2026-0003', nom: 'CAMARA', prenom: 'Fanta', sexe: 'F'),
      anneeId: annee,
      classeId: primaire.id,
    );
    await note(camara, mathsP.id, 12, 1200);
    await note(camara, mathsP.id, 3, 1600);
  });

  tearDown(() async => gdb.fermer());

  FormulesCalcul modele(Calendrier c, String cle) =>
      FormulesCalcul.depuisModele(cle, c.periodesFormules, prefixe: c.prefixePeriode)!;

  /// Enregistre, pour [cycle] et l'année, les formules construites sur le
  /// calendrier actuel (ce que fait l'écran « Formules de calcul »).
  Future<void> activer(Cycle cycle, FormulesCalcul Function(Calendrier base) fabrique) async {
    final base = await s.calendriers.lire(annee, cycle: cycle);
    await s.calendriers.enregistrer(
      annee,
      base.copyWith(formules: fabrique(base)),
      cycle: cycle,
    );
  }

  Future<void> retirer(Cycle cycle) async {
    final base = await s.calendriers.lire(annee, cycle: cycle);
    await s.calendriers.enregistrer(annee, base.copyWith(sansFormules: true), cycle: cycle);
  }

  Future<Map<String, CalculClasse>> charger() async {
    final calculs = await chargerToutesLesClasses(s, annee);
    return {for (final c in calculs) c.classe.classe.nom: c};
  }

  Portee semestre1(CalculClasse c) => Portee.periode(c.calendrier.periodes.first);

  Map<int, int?> moyennes(CalculClasse c, Portee p) =>
      {for (final r in c.resultats(p)) r.inscriptionId: r.moyenne};

  Bulletin bulletin(CalculClasse c, Portee p, TypeBulletin type, int inscription) =>
      construireBulletins(
        calcul: c,
        portee: p,
        periodeLibelle: 'Période',
        type: type,
        etablissement: etablissement,
        anneeLibelle: '2026-2027',
        inscriptions: {inscription},
      ).single;

  group('collège : formules écrites', () {
    test('sans formules : le modèle GESCO, formule A par défaut', () async {
      final c = (await charger())['8e A']!;
      expect(c.calendrier.formules, isNull);
      expect(moyennes(c, semestre1(c)), {fort: 1704, faible: 1000});
    });

    test('le modèle A écrit à la main donne les mêmes moyennes que la formule A intégrée',
        () async {
      await activer(Cycle.college, (b) => modele(b, 'formule_a').copyWith(annee: 'moy(S1; S2)'));
      final c = (await charger())['8e A']!;
      expect(c.calendrier.formules, isNotNull);
      expect(moyennes(c, semestre1(c)), {fort: 1704, faible: 1000});
      expect(moyennes(c, const Portee.annee()), {fort: 1704, faible: 1000});
      final note = c.moteur.noteMatiere(c.donnees.first, c.matieres.single.id, semestre1(c));
      expect(note, 1704);
    });

    test('formule de l\'année stricte : pas de moyenne annuelle tant que le semestre 2 est vide',
        () async {
      await activer(Cycle.college, (b) => modele(b, 'formule_a'));
      final c = (await charger())['8e A']!;
      expect(moyennes(c, semestre1(c)), {fort: 1704, faible: 1000});
      // (S1 + S2) / 2 : sans le semestre 2, la formule ne donne pas de résultat,
      // jamais un zéro.
      expect(moyennes(c, const Portee.annee()), {fort: null, faible: null});
      expect(c.moteur.anneeIncomplete(c.donnees.first), isTrue);
      final b = bulletin(c, const Portee.annee(), TypeBulletin.annuel, fort);
      expect(b.moyenne, isNull);
      expect(b.moyenneImprimee, '');
    });

    test('une formule libre : max(janvier ; moyenne des autres mois)', () async {
      await activer(
        Cycle.college,
        (_) => FormulesCalcul(
          periodes: {
            't1': 'max(janvier; moy(octobre; novembre; décembre))',
            't2': 'moy(février; mars; avril; mai; juin)',
          },
          annee: 'moy(S1; S2)',
          modele: 'Formules de test',
        ),
      );
      final c = (await charger())['8e A']!;
      final p = semestre1(c);
      // FORT : max(18,00 ; moy(14 ; 15,33 ; 16) = 15,11) = 18,00. FAIBLE : 10,00.
      expect(moyennes(c, p), {fort: 1800, faible: 1000});
      expect(moyennes(c, const Portee.annee()), {fort: 1800, faible: 1000});
      expect(c.echelleDepassable(p), isFalse);

      final lignes = lignesClassement(c, p);
      expect([for (final l in lignes) l.moyenne], [1800, 1000]);
      expect([for (final l in lignes) l.rang], [1, 2]);
      // 18,00 atteint le palier « Excellent » (18) ; 10,00 est « Passable ».
      expect([for (final l in lignes) l.mention], ['Excellent', 'Passable']);

      // Moyenne de la classe : (18,00 + 10,00) / 2 = 14,00.
      final st = c.stats(p);
      expect(st.seuilsApplicables, isTrue);
      expect(st.moyenneClasse, 1400);
      expect(st.admis, 2);

      final b = bulletin(c, p, TypeBulletin.periodique, fort);
      expect(b.horsEchelle, isFalse);
      expect(b.moyenne, 1800);
      expect(b.moyenneImprimee, '18,00 / 20');
      expect(b.rang, 1);
      expect(b.mention, 'Excellent');
    });

    test('les formules remplacent la formule A, B ou C choisie dans les mentions', () async {
      await activer(Cycle.college, (b) => modele(b, 'formule_a').copyWith(annee: 'moy(S1; S2)'));
      for (final f in FormuleSemestre.values) {
        await s.configs.enregistrer(
          annee,
          ConfigResultats.defaut.avecRegles(formuleSemestre: f),
        );
        final c = (await charger())['8e A']!;
        expect(c.config.formuleSemestre, f);
        expect(moyennes(c, semestre1(c)), {fort: 1704, faible: 1000}, reason: f.code);
      }
    });

    test('formule C écrite : 27,11 et 16,67, hors échelle comme la formule C intégrée', () async {
      await activer(Cycle.college, (b) => modele(b, 'formule_c').copyWith(annee: 'moy(S1; S2)'));
      final c = (await charger())['8e A']!;
      final p = semestre1(c);
      expect(c.config.formuleSemestre, FormuleSemestre.a,
          reason: 'le réglage des mentions n\'est pas modifié');
      expect(moyennes(c, p), {fort: 2711, faible: 1667});
      expect(c.echelleDepassable(p), isTrue);
      expect(c.echelleDepassable(const Portee.annee()), isTrue);
      expect(c.echelleDepassable(Portee.mois(11)), isFalse);

      final st = c.stats(p);
      expect(st.seuilsApplicables, isFalse);
      expect(st.meilleureMoyenne, 2711);
      expect(st.moyenneClasse, 2189);
      expect(st.admis, 0);
      expect(st.tauxReussiteCentiemes, isNull);

      final lignes = lignesClassement(c, p);
      expect([for (final l in lignes) l.rang], [1, 2]);
      expect([for (final l in lignes) l.mention], ['', '']);
      expect([for (final l in lignes) l.decision], ['', '']);

      final b = bulletin(c, p, TypeBulletin.periodique, fort);
      expect(b.horsEchelle, isTrue);
      expect(b.moyenneImprimee, '27,11');
      expect(b.rang, 1);
      expect(b.mention, '');
      expect(b.decision, '');
      expect(b.moyenneClasse, 2189);

      // Un mois reste une moyenne sur 20.
      final mensuel = bulletin(c, Portee.mois(11), TypeBulletin.mensuel, fort);
      expect(mensuel.horsEchelle, isFalse);
      expect(mensuel.moyenneImprimee, '15,33 / 20');
    });

    test('retirer les formules rétablit le modèle GESCO', () async {
      await activer(Cycle.college, (b) => modele(b, 'formule_c').copyWith(annee: 'moy(S1; S2)'));
      final avec = (await charger())['8e A']!;
      expect(moyennes(avec, semestre1(avec)), {fort: 2711, faible: 1667});
      await retirer(Cycle.college);
      final c = (await charger())['8e A']!;
      expect(c.calendrier.formules, isNull);
      expect(moyennes(c, semestre1(c)), {fort: 1704, faible: 1000});
      expect(c.echelleDepassable(semestre1(c)), isFalse);
    });
  });

  group('primaire : formules écrites', () {
    test('sans formules : année = (12 + 16) / 2 = 14,00, incomplète (juin manque)', () async {
      final c = (await charger())['3e A']!;
      expect(c.resultats(const Portee.annee()).single.moyenne, 1400);
      expect(c.moteur.anneeIncomplete(c.donnees.single), isTrue);
    });

    test('(C1 + 3 x C2) / 4 : 15,00 ; la composition de juin n\'est plus attendue', () async {
      await activer(
        Cycle.primaire,
        (b) => modele(b, 'moyenne_mois').copyWith(annee: '(C1 + 3 * C2) / 4'),
      );
      final c = (await charger())['3e A']!;
      // (12 + 3 x 16) / 4 = 60 / 4 = 15,00
      expect(c.resultats(const Portee.annee()).single.moyenne, 1500);
      // Les compositions restent la moyenne du mois.
      expect(moyennes(c, Portee.periode(c.calendrier.periodes[0])), {camara: 1200});
      expect(moyennes(c, Portee.periode(c.calendrier.periodes[1])), {camara: 1600});
      expect(c.moteur.anneeIncomplete(c.donnees.single), isFalse);
      expect(c.echelleDepassable(const Portee.annee()), isFalse);

      final b = bulletin(c, const Portee.annee(), TypeBulletin.annuel, camara);
      expect(b.moyenneImprimee, '15,00 / 20');
    });

    test('année avec une période manquante : la formule stricte ne donne rien', () async {
      await activer(Cycle.primaire, (b) => modele(b, 'moyenne_mois').copyWith(annee: '(C1 + C2 + C3) / 3'));
      final c = (await charger())['3e A']!;
      expect(c.resultats(const Portee.annee()).single.moyenne, isNull);
      // La moyenne des périodes disponibles reste possible avec moy().
      await activer(Cycle.primaire, (b) => modele(b, 'moyenne_mois'));
      final c2 = (await charger())['3e A']!;
      expect(c2.resultats(const Portee.annee()).single.moyenne, 1400);
    });
  });

  group('chaque cycle suit ses formules', () {
    test('des formules au collège ne changent rien au primaire', () async {
      await activer(Cycle.college, (b) => modele(b, 'formule_c').copyWith(annee: 'moy(S1; S2)'));
      final c = (await charger())['3e A']!;
      expect(c.calendrier.formules, isNull);
      expect(c.resultats(const Portee.annee()).single.moyenne, 1400);
      expect(c.echelleDepassable(const Portee.annee()), isFalse);
    });

    test('établissement : la classe hors échelle est mise à part, le primaire compte seul',
        () async {
      await activer(Cycle.college, (b) => modele(b, 'formule_c').copyWith(annee: 'moy(S1; S2)'));
      final classes = await charger();
      final sy = synthetiserEtablissement(
        classes.values.toList(),
        config: classes.values.first.config,
      );
      expect(sy.classesHorsEchelle, ['8e A']);
      expect(sy.nbEvalues, 1);
      expect(sy.moyenneGenerale, 1400);
    });
  });

  group('années', () {
    test('une année archivée garde ses formules et ses résultats', () async {
      await activer(Cycle.college, (b) => modele(b, 'formule_c').copyWith(annee: 'moy(S1; S2)'));
      await s.annees.creer('2027-2028', activer: true);
      await s.annees.archiver(annee);
      final c = (await charger())['8e A']!;
      expect(c.calendrier.formules, isNotNull);
      expect(moyennes(c, semestre1(c)), {fort: 2711, faible: 1667});
      // Les formules de l'année archivée ne se modifient plus.
      await expectLater(
        s.calendriers.enregistrer(
          annee,
          c.calendrier.copyWith(sansFormules: true),
          cycle: Cycle.college,
        ),
        throwsA(isA<ErreurGesco>().having(
          (e) => e.message,
          'message',
          contains('Cette année scolaire est archivée'),
        )),
      );
      expect(moyennes(c, semestre1(c)), {fort: 2711, faible: 1667});
    });

    test('la nouvelle année repart des formules de l\'ancienne mais les change à part',
        () async {
      await activer(Cycle.college, (b) => modele(b, 'formule_c').copyWith(annee: 'moy(S1; S2)'));
      final a2 = await s.annees.creer('2027-2028', copierDepuisAnneeId: annee, activer: true);
      final copie = await s.calendriers.lire(a2.id, cycle: Cycle.college);
      expect(copie.formules!.modele, 'Semestre avec composition : formule C');

      final base = await s.calendriers.lire(a2.id, cycle: Cycle.college);
      await s.calendriers.enregistrer(
        a2.id,
        base.copyWith(formules: modele(base, 'formule_a')),
        cycle: Cycle.college,
      );
      // L'année 2026-2027 n'a pas bougé.
      final c = (await charger())['8e A']!;
      expect(moyennes(c, semestre1(c)), {fort: 2711, faible: 1667});
    });
  });
}
