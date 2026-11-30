import 'package:flutter_test/flutter_test.dart';
import 'package:gesco/app/calcul_classe.dart';
import 'package:gesco/app/construire_bulletins.dart';
import 'package:gesco/app/services.dart';
import 'package:gesco/app/session.dart';
import 'package:gesco/data/gesco_database.dart';
import 'package:gesco/data/modeles_donnees.dart';
import 'package:gesco/documents/modele_bulletin.dart';
import 'package:gesco/documents/pdf_bulletin.dart';
import 'package:gesco/documents/pdf_bulletin_guinee.dart';
import 'package:gesco/documents/polices_pdf.dart';
import 'package:gesco/documents/styles_bulletin.dart';
import 'package:gesco/domain/calendrier.dart';
import 'package:gesco/domain/modeles.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../documents/exemples.dart' show polices;
import '../documents/pdf_bulletin_test.dart' show verifierPdf;

/// Bulletins quand une matière est archivée en cours d'année.
///
/// Collège (8e A), un élève, trois matières de coefficient 2 : Maths, Français,
/// Anglais. L'anglais est archivé à partir de décembre.
///
///            Oct   Nov   Déc
///   Maths    14    10    12
///   Français 16    12    14
///   Anglais  12     8    (plus attendu)
///
/// Moyennes mensuelles (calculées à la main) :
///   Octobre  : (14 × 2 + 16 × 2 + 12 × 2) / 6 = 84 / 6 = 14,00
///   Novembre : (10 × 2 + 12 × 2 +  8 × 2) / 6 = 60 / 6 = 10,00
///   Décembre : (12 × 2 + 14 × 2) / 4          = 52 / 4 = 13,00
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  late PolicesPdf pol;
  late GescoDatabase gdb;
  late Services s;
  late int annee;
  late int classeId;

  setUpAll(() => pol = polices());

  const etablissement = Etablissement(nom: 'Complexe Scolaire Test');

  setUp(() async {
    gdb = await GescoDatabase.ouvrir(
      fabrique: databaseFactoryFfi,
      chemin: inMemoryDatabasePath,
    );
    s = Services(gdb, session: Session.sansControle(), iterations: 2);
    annee = (await s.annees.creer('2026-2027', activer: true)).id;
    final classe = await s.classes.creer(anneeId: annee, nom: '8e A', niveauCode: 8);
    classeId = classe.id;
    final maths = await s.matieres.ajouter(classeId: classeId, nom: 'Maths', coefficient: 200);
    final francais =
        await s.matieres.ajouter(classeId: classeId, nom: 'Français', coefficient: 200);
    final anglais = await s.matieres.ajouter(classeId: classeId, nom: 'Anglais', coefficient: 200);
    final insc = await s.eleves.inscrire(
      Eleve(matricule: '2026-0008', nom: 'BARRY', prenom: 'Oumou', sexe: 'F'),
      anneeId: annee,
      classeId: classeId,
    );
    Future<void> note(int matiere, int mois, int centiemes) => s.notes.enregistrer(
          inscriptionId: insc,
          matiereId: matiere,
          mois: mois,
          saisie: Saisie.valeur(centiemes),
        );
    await note(maths.id, 10, 1400);
    await note(francais.id, 10, 1600);
    await note(anglais.id, 10, 1200);
    await note(maths.id, 11, 1000);
    await note(francais.id, 11, 1200);
    await note(anglais.id, 11, 800);
    // L'anglais n'est plus attendu à partir de décembre, avant la saisie de décembre.
    await s.matieres.archiver(anglais.id, aPartirDuMois: 12);
    await note(maths.id, 12, 1200);
    await note(francais.id, 12, 1400);
  });

  tearDown(() async => gdb.fermer());

  Future<CalculClasse> calcul() async => (await chargerToutesLesClasses(s, annee)).single;

  Bulletin bulletin(CalculClasse c, Portee portee, TypeBulletin type, String libelle) =>
      construireBulletins(
        calcul: c,
        portee: portee,
        periodeLibelle: libelle,
        type: type,
        etablissement: etablissement,
        anneeLibelle: '2026-2027',
      ).single;

  List<String> matieres(Bulletin b) => [for (final l in b.lignes) l.matiere];

  group('bulletin mensuel', () {
    test('octobre : l\'anglais figure encore sur le bulletin, avec ses notes', () async {
      final b = bulletin(await calcul(), const Portee.mois(10), TypeBulletin.mensuel, 'Octobre');
      expect(matieres(b), ['Maths', 'Français', 'Anglais']);
      expect(b.moyenne, 1400);
      final t = totauxGuinee(b);
      // Coefficients 2 + 2 + 2 = 6 ; points (14 + 16 + 12) × 2 = 84,00 ; 84 / 6 = 14,00.
      expect(t.coefficients, 600);
      expect(t.points, 8400);
    });

    test('novembre : l\'anglais figure encore', () async {
      final b = bulletin(await calcul(), const Portee.mois(11), TypeBulletin.mensuel, 'Novembre');
      expect(matieres(b), ['Maths', 'Français', 'Anglais']);
      expect(b.moyenne, 1000);
    });

    test('décembre : l\'anglais n\'est plus sur le bulletin et la moyenne est sur deux matières',
        () async {
      final b = bulletin(await calcul(), const Portee.mois(12), TypeBulletin.mensuel, 'Décembre');
      expect(matieres(b), ['Maths', 'Français']);
      expect(b.moyenne, 1300);
      final t = totauxGuinee(b);
      // Coefficients 2 + 2 = 4 ; points (12 + 14) × 2 = 52,00 ; 52 / 4 = 13,00.
      expect(t.coefficients, 400);
      expect(t.points, 5200);
    });
  });

  group('bulletin de semestre', () {
    test('l\'anglais, archivé en cours de période, y figure et n\'est pas signalé comme varié',
        () async {
      final c = await calcul();
      final s1 = c.calendrier.periodes.first;
      final b = bulletin(c, Portee.periode(s1), TypeBulletin.periodique, s1.libelle);
      expect(matieres(b), ['Maths', 'Français', 'Anglais']);
      // Archiver une matière ne change pas son coefficient : pas d'astérisque.
      expect([for (final l in b.lignes) l.coefficient], [200, 200, 200]);
      expect([for (final l in b.lignes) l.coefficientVarie], [false, false, false]);
      expect(coefficientsVarient(b), isFalse);
    });

    test('les PDF se génèrent sur une page, dans le Modèle Guinée et dans un style classique',
        () async {
      final c = await calcul();
      final s1 = c.calendrier.periodes.first;
      final bulletins = [
        bulletin(c, Portee.periode(s1), TypeBulletin.periodique, s1.libelle),
        bulletin(c, const Portee.mois(12), TypeBulletin.mensuel, 'Décembre'),
      ];
      for (final b in bulletins) {
        for (final style in [StyleBulletin.modeleGuineeStyle, StyleBulletin.classiqueBleu]) {
          final pdf = await genererBulletinsPdf([b], style: style, polices: pol);
          verifierPdf(pdf);
          expect(pdf.pages, 1, reason: '${b.periodeLibelle} / ${style.nom}');
        }
      }
    });
  });

  group('matière archivée dès le début', () {
    test('une matière archivée avant toute note ne figure sur aucun bulletin', () async {
      final dessin = await s.matieres.ajouter(classeId: classeId, nom: 'Dessin', coefficient: 100);
      await s.matieres.archiver(dessin.id, aPartirDuMois: 10);
      // Le mois d'octobre est déjà noté pour les autres matières, mais pas pour
      // Dessin ; l'archivage dès octobre est donc possible.
      final c = await calcul();
      final s1 = c.calendrier.periodes.first;
      for (final b in [
        bulletin(c, const Portee.mois(10), TypeBulletin.mensuel, 'Octobre'),
        bulletin(c, const Portee.mois(12), TypeBulletin.mensuel, 'Décembre'),
        bulletin(c, Portee.periode(s1), TypeBulletin.periodique, s1.libelle),
      ]) {
        expect(matieres(b), isNot(contains('Dessin')), reason: b.periodeLibelle);
      }
      // Les moyennes d'octobre ne changent pas : Dessin n'a jamais été attendue.
      expect(bulletin(c, const Portee.mois(10), TypeBulletin.mensuel, 'Octobre').moyenne, 1400);
    });
  });

  group('classe archivée', () {
    test('ses bulletins restent produits à l\'identique', () async {
      final avant = bulletin(await calcul(), const Portee.mois(10), TypeBulletin.mensuel, 'Octobre');
      await s.classes.archiver(classeId);
      // La classe n'est plus dans les listes de l'année en cours...
      expect(await chargerToutesLesClasses(s, annee), isEmpty);
      // ...mais ses données, et donc ses bulletins, sont intacts.
      final classes = await s.classes.lister(annee, inclureArchivees: true);
      final c = (await chargerToutesLesClasses(s, annee, classes: classes)).single;
      final apres = bulletin(c, const Portee.mois(10), TypeBulletin.mensuel, 'Octobre');
      expect(matieres(apres), matieres(avant));
      expect(apres.moyenne, avant.moyenne);
      expect(apres.moyenne, 1400);
      expect(apres.rang, avant.rang);
    });
  });
}
