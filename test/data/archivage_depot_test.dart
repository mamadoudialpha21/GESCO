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
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Matcher refus(String texte) =>
    throwsA(isA<ErreurGesco>().having((e) => e.message, 'message', contains(texte)));

/// Archivage des classes et des matières, de bout en bout.
///
/// Classe 7e A : Maths (coefficient 4), Français (3), Anglais (2) ; deux élèves.
///   A : Maths 15, Français 12, Anglais 10 ; B : Maths 10, Français 16, Anglais 16.
/// Octobre (calculé à la main) :
///   A : (15x4 + 12x3 + 10x2) / 9 = 116 / 9 = 12,888... -> 12,89
///   B : (10x4 + 16x3 + 16x2) / 9 = 120 / 9 = 13,333... -> 13,33   (B premier)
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

  Future<void> saisirMois(int mois, {bool avecAnglais = true}) async {
    await note(inscriptionA, maths, mois, 1500);
    await note(inscriptionA, francais, mois, 1200);
    await note(inscriptionB, maths, mois, 1000);
    await note(inscriptionB, francais, mois, 1600);
    if (avecAnglais) {
      await note(inscriptionA, anglais, mois, 1000);
      await note(inscriptionB, anglais, mois, 1600);
    }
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

  group('archivage d\'une classe', () {
    test('une classe archivée disparaît des listes de l\'année en cours, avec ses données',
        () async {
      await saisirMois(10);
      await s.classes.archiver(classeId);

      expect(await s.classes.lister(annee), isEmpty);
      final toutes = await s.classes.lister(annee, inclureArchivees: true);
      expect(toutes.single.classe.archivee, isTrue);
      expect(toutes.single.nbEleves, 2);
      expect(toutes.single.nbMatieres, 3);
      expect(await s.classes.lister(annee, inclureArchivees: false), isEmpty);
      // Les élèves et les notes sont intacts.
      expect((await s.classes.obtenir(classeId))!.archivee, isTrue);
      expect(await gdb.db.query('note'), hasLength(6));
    });

    test('la restauration remet la classe dans les listes', () async {
      await s.classes.archiver(classeId);
      await s.classes.archiver(classeId, archivee: false);
      final liste = await s.classes.lister(annee);
      expect(liste.single.classe.archivee, isFalse);
    });

    test('archiver deux fois ne change rien', () async {
      await s.classes.archiver(classeId);
      await s.classes.archiver(classeId);
      expect((await s.classes.obtenir(classeId))!.archivee, isTrue);
    });

    test('une classe archivée reste visible dans une ancienne année', () async {
      await s.classes.archiver(classeId);
      final suivante = await s.annees.creer('2027-2028', activer: true);
      // 2026-2027 n'est plus l'année active : c'est une ancienne année.
      final ancienne = await s.classes.lister(annee);
      expect(ancienne.single.classe.archivee, isTrue);
      expect(ancienne.single.classe.nom, '7e A');
      // L'année en cours n'a pas de classe.
      expect(await s.classes.lister(suivante.id), isEmpty);
    });

    test('une année archivée n\'est pas modifiée : l\'archivage de sa classe est refusé',
        () async {
      await s.annees.creer('2027-2028', activer: true);
      await s.annees.archiver(annee);
      await expectLater(s.classes.archiver(classeId), refus('est archivée'));
      expect((await s.classes.obtenir(classeId))!.archivee, isFalse);
    });

    test('une classe inconnue : erreur claire', () async {
      await expectLater(s.classes.archiver(9999), refus('Classe introuvable'));
    });

    test('les résultats d\'une classe archivée restent calculables (classes données)', () async {
      await saisirMois(10);
      await s.classes.archiver(classeId);
      final classes = await s.classes.lister(annee, inclureArchivees: true);
      final calculs = await chargerToutesLesClasses(s, annee, classes: classes);
      final r = {
        for (final x in calculs.single.resultats(const Portee.mois(10))) x.inscriptionId: x.moyenne,
      };
      expect(r, {inscriptionA: 1289, inscriptionB: 1333});
    });
  });

  group('archivage d\'une matière', () {
    test('rien n\'est noté : archivée dès octobre, restaurée dès octobre', () async {
      await s.matieres.archiver(anglais);
      var m = await matiere(anglais);
      expect(m.archivee, isTrue);
      expect(m.anciennes, isEmpty);
      expect(m.archiveeAu(10), isTrue);
      expect(m.archiveeAu(6), isTrue);

      await s.matieres.archiver(anglais, archivee: false);
      m = await matiere(anglais);
      expect(m.archivee, isFalse);
      expect(m.anciennes, isEmpty);
    });

    test('des notes en octobre et novembre : par défaut l\'archivage commence en décembre',
        () async {
      await saisirMois(10);
      await saisirMois(11);
      expect(await s.matieres.premierMoisCoefficientModifiable(anglais), 12);
      await s.matieres.archiver(anglais);
      final m = await matiere(anglais);
      expect(m.archivee, isTrue);
      expect(m.anciennes, [const VersionCoef(jusquAuMois: 11, coefficient: 200)]);
      expect(m.archiveeAu(11), isFalse);
      expect(m.archiveeAu(12), isTrue);
      expect(m.coefficientAChange, isFalse, reason: 'l\'archivage n\'est pas un changement de coefficient');
    });

    test('les mois déjà notés gardent la matière : moyennes et rangs inchangés', () async {
      await saisirMois(10);
      await saisirMois(11);
      final moyennesAvant = [await moyennes(10), await moyennes(11)];
      final rangsAvant = [await rangs(10), await rangs(11)];
      expect(moyennesAvant[0], {inscriptionA: 1289, inscriptionB: 1333});
      expect(rangsAvant[0], {inscriptionA: 2, inscriptionB: 1});

      await s.matieres.archiver(anglais, aPartirDuMois: 12);

      expect([await moyennes(10), await moyennes(11)], moyennesAvant);
      expect([await rangs(10), await rangs(11)], rangsAvant);
    });

    test('à partir de décembre, la matière sort de la moyenne et le classement suit', () async {
      await saisirMois(10);
      await saisirMois(11);
      await s.matieres.archiver(anglais, aPartirDuMois: 12);
      // Décembre : l'anglais n'est plus attendu. Maths et français seulement.
      await saisirMois(12, avecAnglais: false);
      // A : (15x4 + 12x3) / 7 = 96 / 7 = 13,714... -> 13,71
      // B : (10x4 + 16x3) / 7 = 88 / 7 = 12,571... -> 12,57   (A premier)
      expect(await moyennes(12), {inscriptionA: 1371, inscriptionB: 1257});
      expect(await rangs(12), {inscriptionA: 1, inscriptionB: 2});
      final c = await calcul();
      final decembre = c.resultats(const Portee.mois(12));
      expect(decembre.every((r) => !r.incomplet), isTrue,
          reason: 'sans note d\'anglais, décembre n\'est pas incomplet');
    });

    test('un mois noté ne peut pas être archivé : refus clair, premier mois possible indiqué',
        () async {
      await saisirMois(10);
      await saisirMois(11);
      await expectLater(
        s.matieres.archiver(anglais, aPartirDuMois: 11),
        refus('ne peut pas être archivée à partir de Novembre'),
      );
      await expectLater(
        s.matieres.archiver(anglais, aPartirDuMois: 11),
        refus('Choisissez Décembre ou un mois suivant'),
      );
      expect((await matiere(anglais)).archivee, isFalse);
    });

    test('un mois verrouillé ne peut pas être archivé', () async {
      await s.notes.verrouiller(classeId, 10);
      await expectLater(
        s.matieres.archiver(anglais, aPartirDuMois: 10),
        refus('ne peut pas être archivée à partir de Octobre'),
      );
      await s.matieres.archiver(anglais, aPartirDuMois: 11);
      expect((await matiere(anglais)).archiveeAu(11), isTrue);
      expect((await matiere(anglais)).archiveeAu(10), isFalse);
    });

    test('tous les mois verrouillés : plus d\'archivage possible', () async {
      for (final mois in [10, 11, 12, 1, 2, 3, 4, 5, 6]) {
        await s.notes.verrouiller(classeId, mois);
      }
      await expectLater(
        s.matieres.archiver(anglais),
        refus('ne peut plus être archivée dans cette classe'),
      );
      expect(await s.matieres.premierMoisCoefficientModifiable(anglais), isNull);
    });

    test('mois invalide : erreur claire', () async {
      await expectLater(s.matieres.archiver(anglais, aPartirDuMois: 7), refus('Mois invalide'));
    });

    test('restaurer : les mois archivés avant la restauration le restent', () async {
      await saisirMois(10);
      await s.matieres.archiver(anglais, aPartirDuMois: 11);
      await s.matieres.archiver(anglais, archivee: false, aPartirDuMois: 2);
      final m = await matiere(anglais);
      expect(m.archivee, isFalse);
      expect([for (final mois in [10, 11, 12, 1, 2, 3, 6]) m.archiveeAu(mois)],
          [false, true, true, true, false, false, false]);
    });

    test('restaurer sans mois : dès le premier mois libre, retour à l\'état d\'avant', () async {
      await saisirMois(10);
      await s.matieres.archiver(anglais); // dès novembre
      await s.matieres.archiver(anglais, archivee: false);
      final m = await matiere(anglais);
      expect(m.archivee, isFalse);
      expect(m.anciennes, isEmpty);
    });

    test('un changement de coefficient garde l\'archivage de chaque mois', () async {
      await saisirMois(10);
      await s.matieres.archiver(anglais, aPartirDuMois: 1);
      // Le coefficient passe de 2 à 3 dès novembre ; janvier à juin restent archivés.
      await s.matieres.modifier(anglais, coefficient: 300, aPartirDuMois: 11);
      final m = await matiere(anglais);
      expect(m.coefficientAu(10), 200);
      expect(m.coefficientAu(11), 300);
      expect(m.coefficientAu(6), 300);
      expect(m.archiveeAu(12), isFalse);
      expect(m.archiveeAu(1), isTrue);
      expect(m.archiveeAu(6), isTrue);
      expect(m.archivee, isTrue);
    });

    test('la copie de matières entre classes ignore les matières archivées', () async {
      await s.matieres.archiver(anglais);
      final autre =
          (await s.classes.creer(anneeId: annee, nom: '7e B', niveau: '', niveauCode: 7)).id;
      // Précondition : la nouvelle classe n'a aucune matière (pas de programme).
      expect(await s.matieres.lister(autre), isEmpty);
      final avant = (await s.matieres.lister(autre)).length;
      final copiees = await s.matieres.copier(depuisClasseId: classeId, versClasseId: autre);
      final noms = [for (final m in await s.matieres.lister(autre)) m.nom];
      expect(noms, isNot(contains('Anglais')));
      expect(copiees, noms.length - avant);
    });

    test('une matière archivée ne peut pas être supprimée si elle a des notes', () async {
      await saisirMois(10);
      await s.matieres.archiver(anglais);
      await expectLater(s.matieres.supprimer(anglais), refus('Impossible de supprimer'));
    });
  });
}
