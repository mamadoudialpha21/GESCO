import 'package:flutter_test/flutter_test.dart';
import 'package:gesco/app/calcul_classe.dart';
import 'package:gesco/app/services.dart';
import 'package:gesco/app/session.dart';
import 'package:gesco/data/erreurs.dart';
import 'package:gesco/data/gesco_database.dart';
import 'package:gesco/data/modeles_donnees.dart';
import 'package:gesco/domain/calendrier.dart';
import 'package:gesco/domain/historique_coefficients.dart';
import 'package:gesco/domain/modeles.dart';
import 'package:gesco/domain/niveaux.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Matcher refus(String texte) =>
    throwsA(isA<ErreurGesco>().having((e) => e.message, 'message', contains(texte)));

/// Historique des coefficients, de bout en bout : base de données -> moteur.
///
/// Un coefficient modifié en cours d'année s'applique à partir d'un mois ; les
/// mois déjà notés, évalués ou verrouillés gardent l'ancien coefficient.
void main() {
  sqfliteFfiInit();

  late GescoDatabase gdb;
  late Services s;
  late int annee;
  late int classeId;
  late int maths;
  late int francais;
  late int anglais;
  late int inscriptionA;
  late int inscriptionB;

  Future<MatiereClasse> matiere(int id) async =>
      (await s.matieres.lister(classeId)).firstWhere((m) => m.id == id);

  Future<void> note(int inscription, int matiereId, int mois, int centiemes) =>
      s.notes.enregistrer(
        inscriptionId: inscription,
        matiereId: matiereId,
        mois: mois,
        saisie: Saisie.valeur(centiemes),
      );

  /// A : Maths 15, Français 12, Anglais 10. B : Maths 10, Français 16, Anglais 16.
  Future<void> saisirMois(int mois) async {
    await note(inscriptionA, maths, mois, 1500);
    await note(inscriptionA, francais, mois, 1200);
    await note(inscriptionA, anglais, mois, 1000);
    await note(inscriptionB, maths, mois, 1000);
    await note(inscriptionB, francais, mois, 1600);
    await note(inscriptionB, anglais, mois, 1600);
  }

  Future<CalculClasse> calcul() async =>
      (await chargerToutesLesClasses(s, annee)).singleWhere((c) => c.classe.classe.id == classeId);

  Future<Map<int, int?>> moyennes(int mois) async {
    final c = await calcul();
    return {for (final r in c.resultats(Portee.mois(mois))) r.inscriptionId: r.moyenne};
  }

  Future<Map<int, int?>> rangs(int mois) async {
    final c = await calcul();
    return {for (final r in c.resultats(Portee.mois(mois))) r.inscriptionId: r.rang};
  }

  setUp(() async {
    gdb = await GescoDatabase.ouvrir(
      fabrique: databaseFactoryFfi,
      chemin: inMemoryDatabasePath,
    );
    s = Services(gdb, session: Session.sansControle(), iterations: 2);
    annee = (await s.annees.creer('2026-2027', activer: true)).id;
    classeId = (await s.classes.creer(anneeId: annee, nom: '7e A', niveau: '', niveauCode: 7)).id;
    maths = (await s.matieres.ajouter(classeId: classeId, nom: 'Maths', coefficient: 400)).id;
    francais = (await s.matieres.ajouter(classeId: classeId, nom: 'Français', coefficient: 300)).id;
    anglais = (await s.matieres.ajouter(classeId: classeId, nom: 'Anglais', coefficient: 200)).id;
    inscriptionA = await s.eleves.inscrire(
      Eleve(matricule: '2026-0001', nom: 'DIALLO', prenom: 'Aminata', sexe: 'F'),
      anneeId: annee,
      classeId: classeId,
    );
    inscriptionB = await s.eleves.inscrire(
      Eleve(matricule: '2026-0002', nom: 'BARRY', prenom: 'Mamadou', sexe: 'M'),
      anneeId: annee,
      classeId: classeId,
    );
  });

  tearDown(() async => gdb.fermer());

  group('changement de coefficient dans une classe', () {
    test('rien n\'est noté : le nouveau coefficient vaut pour toute l\'année, sans historique',
        () async {
      await s.matieres.modifier(maths, coefficient: 800);
      final m = await matiere(maths);
      expect(m.coefficient, 800);
      expect(m.anciennes, isEmpty);
      expect(m.coefficientAChange, isFalse);
      expect(m.coefficientAu(10), 800);
    });

    test('des notes en octobre : par défaut le changement commence en novembre', () async {
      await saisirMois(10);
      expect(await s.matieres.premierMoisCoefficientModifiable(maths), 11);
      await s.matieres.modifier(maths, coefficient: 800);
      final m = await matiere(maths);
      expect(m.coefficient, 800);
      expect(m.anciennes, [const VersionCoef(jusquAuMois: 10, coefficient: 400)]);
      expect(m.coefficientAu(10), 400);
      expect(m.coefficientAu(11), 800);
      // Les notes brutes ne bougent pas.
      final notes = await gdb.db.query('note', where: 'matiere_id = ?', whereArgs: [maths]);
      expect([for (final n in notes) n['valeur']], [1500, 1000]);
    });

    test('mois choisi : octobre et novembre gardent leurs moyennes et leurs rangs', () async {
      await saisirMois(10);
      await saisirMois(11);
      final avantMoyennes = await moyennes(10);
      final avantRangs = await rangs(10);
      // A : (15x4 + 12x3 + 10x2) / 9 = 116 / 9 = 12,89 ; B : 120 / 9 = 13,33.
      expect(avantMoyennes, {inscriptionA: 1289, inscriptionB: 1333});
      expect(avantRangs, {inscriptionA: 2, inscriptionB: 1});

      await s.matieres.modifier(maths, coefficient: 800, aPartirDuMois: 12);
      await saisirMois(12);

      // Octobre et novembre : identiques à avant le changement.
      for (final mois in [10, 11]) {
        expect(await moyennes(mois), avantMoyennes, reason: 'mois $mois');
        expect(await rangs(mois), avantRangs, reason: 'mois $mois');
      }
      // Décembre, Maths à 8 :
      // A : (15x8 + 12x3 + 10x2) / 13 = 176 / 13 = 13,54 ; B : (10x8 + 16x3 + 16x2) / 13 = 160 / 13 = 12,31.
      expect(await moyennes(12), {inscriptionA: 1354, inscriptionB: 1231});
      expect(await rangs(12), {inscriptionA: 1, inscriptionB: 2});
    });

    test('un mois déjà noté est refusé, rien n\'est modifié', () async {
      await saisirMois(10);
      await saisirMois(11);
      await expectLater(
        s.matieres.modifier(maths, coefficient: 800, aPartirDuMois: 10),
        refus('Novembre a déjà des notes'),
      );
      await expectLater(
        s.matieres.modifier(maths, coefficient: 800, aPartirDuMois: 11),
        refus('Choisissez Décembre'),
      );
      final m = await matiere(maths);
      expect(m.coefficient, 400);
      expect(m.anciennes, isEmpty);
      expect(await moyennes(10), {inscriptionA: 1289, inscriptionB: 1333});
    });

    test('le refus ne dépend que de la matière modifiée : une autre matière reste libre', () async {
      // Seule la matière Maths a des notes en octobre.
      await note(inscriptionA, maths, 10, 1500);
      await s.matieres.modifier(francais, coefficient: 600, aPartirDuMois: 10);
      expect((await matiere(francais)).coefficientAu(10), 600);
      await expectLater(
        s.matieres.modifier(maths, coefficient: 600, aPartirDuMois: 10),
        refus('a déjà des notes'),
      );
    });

    test('un mois verrouillé garde l\'ancien coefficient même sans note', () async {
      await s.notes.verrouiller(classeId, 11);
      expect(await s.matieres.premierMoisCoefficientModifiable(maths), 12);
      await expectLater(
        s.matieres.modifier(maths, coefficient: 800, aPartirDuMois: 11),
        refus('Novembre a déjà des notes ou est verrouillé'),
      );
      await s.matieres.modifier(maths, coefficient: 800);
      final m = await matiere(maths);
      expect(m.coefficientAu(11), 400);
      expect(m.coefficientAu(12), 800);
    });

    test('une évaluation compte comme un mois déjà touché, même sans note', () async {
      await gdb.db.insert('evaluation', {
        'classe_id': classeId,
        'matiere_id': maths,
        'mois': 12,
        'type': 'devoir',
        'titre': 'Devoir 1',
        'cree_le': '2026-12-01',
      });
      expect(await s.matieres.premierMoisCoefficientModifiable(maths), 1);
      await expectLater(
        s.matieres.modifier(maths, coefficient: 800, aPartirDuMois: 12),
        refus('a déjà des notes'),
      );
    });

    test('tous les mois verrouillés : le coefficient ne peut plus changer', () async {
      await s.notes.verrouiller(classeId, 6);
      expect(await s.matieres.premierMoisCoefficientModifiable(maths), isNull);
      await expectLater(
        s.matieres.modifier(maths, coefficient: 800),
        refus('tous les mois ont déjà des notes ou sont verrouillés'),
      );
      expect((await matiere(maths)).coefficient, 400);
      // Le nom reste modifiable.
      await s.matieres.modifier(maths, nom: 'Mathématiques');
      expect((await matiere(maths)).nom, 'Mathématiques');
    });

    test('deux changements successifs : trois coefficients dans l\'année', () async {
      await saisirMois(10);
      await saisirMois(11);
      await s.matieres.modifier(maths, coefficient: 800, aPartirDuMois: 12);
      await s.matieres.modifier(maths, coefficient: 600, aPartirDuMois: 3);
      final m = await matiere(maths);
      expect(m.coefficient, 600);
      expect(m.anciennes, [
        const VersionCoef(jusquAuMois: 11, coefficient: 400),
        const VersionCoef(jusquAuMois: 2, coefficient: 800),
      ]);
      expect([for (final mois in [10, 11, 12, 1, 2, 3, 4, 5, 6]) m.coefficientAu(mois)],
          [400, 400, 800, 800, 800, 600, 600, 600, 600]);
    });

    test('changer seulement le nom ou le barème ne crée pas d\'historique', () async {
      await saisirMois(10);
      await s.matieres.modifier(maths, nom: 'Mathématiques');
      await s.matieres.modifier(maths, coefficient: 400); // même valeur
      final m = await matiere(maths);
      expect(m.nom, 'Mathématiques');
      expect(m.anciennes, isEmpty);
    });

    test('caractère facultatif : même règle, à partir d\'un mois', () async {
      await saisirMois(10);
      await s.matieres.modifier(anglais, facultative: true, aPartirDuMois: 12);
      final m = await matiere(anglais);
      expect(m.facultative, isTrue);
      expect(m.versCoef().facultativeAu(11), isFalse);
      expect(m.versCoef().facultativeAu(12), isTrue);
      // Octobre garde l'anglais dans la moyenne : A = 116 / 9 = 12,89.
      expect((await moyennes(10))[inscriptionA], 1289);
    });

    test('mois invalide refusé', () async {
      await expectLater(
        s.matieres.modifier(maths, coefficient: 800, aPartirDuMois: 7),
        refus('Mois invalide'),
      );
    });

    test('la table d\'historique suit la suppression de la matière', () async {
      await s.matieres.modifier(maths, coefficient: 800, aPartirDuMois: 3);
      // Pas de note : la matière peut être supprimée ; son historique disparaît avec elle.
      expect(await gdb.db.query('matiere_coefficient_historique'), hasLength(1));
      await s.matieres.supprimer(maths);
      expect(await gdb.db.query('matiere_coefficient_historique'), isEmpty);
      expect(await gdb.verifierIntegrite(), isEmpty);
    });
  });

  group('changement depuis le programme du cycle', () {
    late int programmeMaths;
    late int classeB;

    setUp(() async {
      // Le programme du collège donne « Algèbre » aux classes du collège ; on
      // ajoute une seconde classe et des notes dans la première seulement.
      classeB = (await s.classes.creer(anneeId: annee, nom: '7e B', niveau: '', niveauCode: 7)).id;
      final (m, _) = await s.programmes.ajouter(
        anneeId: annee,
        cycle: Cycle.college,
        nom: 'Algèbre',
        coefficient: 400,
      );
      programmeMaths = m.id;
    });

    Future<MatiereClasse> algebre(int classe) async =>
        (await s.matieres.lister(classe)).firstWhere((x) => x.nom == 'Algèbre');

    test('classe sans note : toute l\'année ; classe avec notes : à partir du premier mois libre',
        () async {
      await note(inscriptionA, (await algebre(classeId)).id, 10, 1500);
      final r = await s.programmes.modifier(programmeMaths, coefficient: 800);

      expect(r.modifiees, 2);
      // 7e B : aucun mois noté, le nouveau coefficient vaut dès octobre.
      final b = await algebre(classeB);
      expect(b.coefficient, 800);
      expect(b.anciennes, isEmpty);
      // 7e A : octobre est noté, il garde 4 ; novembre à juin passent à 8.
      final a = await algebre(classeId);
      expect(a.coefficient, 800);
      expect(a.coefficientAu(10), 400);
      expect(a.coefficientAu(11), 800);
      // Le message dit dans quelle classe le début a été décalé.
      expect(r.decalees, hasLength(1));
      expect(r.decalees.single, contains('7e A'));
      expect(r.decalees.single, contains('Novembre'));
      expect(r.resume, contains('Novembre'));
      // Le programme lui-même garde la nouvelle valeur (classes créées ensuite).
      final prog = await s.programmes.lister(annee, Cycle.college);
      expect(prog.singleWhere((p) => p.id == programmeMaths).coefficient, 800);
    });

    test('mois demandé : chaque classe commence au mois demandé, ou plus tard si déjà noté',
        () async {
      await note(inscriptionA, (await algebre(classeId)).id, 10, 1500);
      await note(inscriptionA, (await algebre(classeId)).id, 11, 1500);
      final r = await s.programmes.modifier(programmeMaths, coefficient: 800, aPartirDuMois: 11);

      // 7e B : à partir de novembre comme demandé.
      final b = await algebre(classeB);
      expect(b.coefficientAu(10), 400);
      expect(b.coefficientAu(11), 800);
      // 7e A : novembre est noté, le changement commence en décembre.
      final a = await algebre(classeId);
      expect(a.coefficientAu(11), 400);
      expect(a.coefficientAu(12), 800);
      expect(r.decalees, hasLength(1));
      expect(r.decalees.single, contains('7e A'));
      expect(r.decalees.single, contains('Décembre'));
    });

    test('classe dont tous les mois sont verrouillés : coefficient conservé et signalé', () async {
      await s.notes.verrouiller(classeId, 6);
      final r = await s.programmes.modifier(programmeMaths, coefficient: 800);
      expect((await algebre(classeId)).coefficient, 400);
      expect((await algebre(classeB)).coefficient, 800);
      expect(r.conservees, hasLength(1));
      expect(r.conservees.single, contains('reste 4 dans la classe 7e A'));
    });
  });
}
