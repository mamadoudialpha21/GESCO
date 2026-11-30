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

/// Bulletins quand le coefficient d'une matière change en cours d'année.
///
/// Collège (8e A), un élève. Maths avait le coefficient 2 jusqu'en novembre,
/// il a le coefficient 4 à partir de décembre ; Français garde le coefficient 2.
///
///            Oct   Nov   Déc
///   Maths    14    10    12
///   Français 16    12    14
///
/// Moyennes mensuelles (calculées à la main) :
///   Octobre  : (14 × 2 + 16 × 2) / 4 = 60 / 4 = 15,00
///   Novembre : (10 × 2 + 12 × 2) / 4 = 44 / 4 = 11,00
///   Décembre : (12 × 4 + 14 × 2) / 6 = 76 / 6 = 12,666... -> 12,67
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  late PolicesPdf pol;
  late GescoDatabase gdb;
  late Services s;
  late int annee;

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
    final maths = await s.matieres.ajouter(classeId: classe.id, nom: 'Maths', coefficient: 200);
    final francais =
        await s.matieres.ajouter(classeId: classe.id, nom: 'Français', coefficient: 200);
    final insc = await s.eleves.inscrire(
      Eleve(matricule: '2026-0008', nom: 'BARRY', prenom: 'Oumou', sexe: 'F'),
      anneeId: annee,
      classeId: classe.id,
    );
    Future<void> note(int matiere, int mois, int centiemes) => s.notes.enregistrer(
          inscriptionId: insc,
          matiereId: matiere,
          mois: mois,
          saisie: Saisie.valeur(centiemes),
        );
    await note(maths.id, 10, 1400);
    await note(francais.id, 10, 1600);
    await note(maths.id, 11, 1000);
    await note(francais.id, 11, 1200);
    // Maths passe de 2 à 4 à partir de décembre, avant la saisie de décembre.
    await s.matieres.modifier(maths.id, coefficient: 400, aPartirDuMois: 12);
    await note(maths.id, 12, 1200);
    await note(francais.id, 12, 1400);
  });

  tearDown(() async => gdb.fermer());

  Future<CalculClasse> calcul() async =>
      (await chargerToutesLesClasses(s, annee)).single;

  Bulletin bulletin(CalculClasse c, Portee portee, TypeBulletin type, String libelle) =>
      construireBulletins(
        calcul: c,
        portee: portee,
        periodeLibelle: libelle,
        type: type,
        etablissement: etablissement,
        anneeLibelle: '2026-2027',
      ).single;

  group('bulletin mensuel', () {
    test('octobre : ancien coefficient 2, rien n\'est signalé', () async {
      final b = bulletin(await calcul(), const Portee.mois(10), TypeBulletin.mensuel, 'Octobre');
      expect([for (final l in b.lignes) l.coefficient], [200, 200]);
      expect([for (final l in b.lignes) l.coefficientVarie], [false, false]);
      expect(b.moyenne, 1500);
      final t = totauxGuinee(b);
      // Coefficients 2 + 2 = 4 ; points 14 × 2 + 16 × 2 = 60,00 ; 60 / 4 = 15,00.
      expect(t.coefficients, 400);
      expect(t.points, 6000);
      expect(coefficientsVarient(b), isFalse);
    });

    test('décembre : nouveau coefficient 4, la moyenne et les totaux le suivent', () async {
      final b = bulletin(await calcul(), const Portee.mois(12), TypeBulletin.mensuel, 'Décembre');
      expect([for (final l in b.lignes) l.coefficient], [400, 200]);
      expect([for (final l in b.lignes) l.coefficientVarie], [false, false]);
      expect(b.moyenne, 1267);
      final t = totauxGuinee(b);
      // Coefficients 4 + 2 = 6 ; points 12 × 4 + 14 × 2 = 76,00 ; 76 / 6 = 12,67.
      expect(t.coefficients, 600);
      expect(t.points, 7600);
      expect(coefficientsVarient(b), isFalse);
    });

    test('le bulletin d\'octobre ne change pas après le changement de coefficient', () async {
      // Même valeur que celle calculée avant la modification (15,00) : voir setUp.
      final b = bulletin(await calcul(), const Portee.mois(10), TypeBulletin.mensuel, 'Octobre');
      expect(b.moyenne, 1500);
      expect(b.rang, 1);
    });
  });

  group('bulletin de semestre : coefficient changé pendant la période', () {
    test('la ligne Maths est signalée, pas la ligne Français', () async {
      final c = await calcul();
      final s1 = c.calendrier.periodes.first;
      final b = bulletin(c, Portee.periode(s1), TypeBulletin.periodique, s1.libelle);
      // Mois notés : octobre, novembre, décembre -> le coefficient affiché est celui
      // de décembre (4) et il a changé pendant ces mois.
      expect(b.lignes[0].matiere, 'Maths');
      expect(b.lignes[0].coefficient, 400);
      expect(b.lignes[0].coefficientVarie, isTrue);
      expect(b.lignes[1].coefficient, 200);
      expect(b.lignes[1].coefficientVarie, isFalse);
      expect(coefficientsVarient(b), isTrue);
    });

    test('novembre (avant le changement) : ancien coefficient, rien n\'est signalé', () async {
      final c = await calcul();
      final b = bulletin(c, const Portee.mois(11), TypeBulletin.mensuel, 'Novembre');
      expect(b.lignes[0].coefficient, 200);
      expect(b.lignes[0].coefficientVarie, isFalse);
    });

    test('les PDF se génèrent sur une page, dans le Modèle Guinée et dans un style classique',
        () async {
      final c = await calcul();
      final s1 = c.calendrier.periodes.first;
      final b = bulletin(c, Portee.periode(s1), TypeBulletin.periodique, s1.libelle);
      for (final style in [StyleBulletin.modeleGuineeStyle, StyleBulletin.classiqueBleu]) {
        final pdf = await genererBulletinsPdf([b], style: style, polices: pol);
        verifierPdf(pdf);
        expect(pdf.pages, 1, reason: style.nom);
      }
    });
  });

  test('la note de coefficient variable est écrite en français', () {
    expect(noteCoefficientVarie, startsWith('* Le coefficient'));
    expect(noteCoefficientVarie, contains('en cours de période'));
  });
}
