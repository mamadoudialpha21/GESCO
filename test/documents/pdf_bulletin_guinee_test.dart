import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gesco/documents/modele_bulletin.dart';
import 'package:gesco/documents/pdf_bulletin.dart';
import 'package:gesco/documents/pdf_bulletin_guinee.dart';
import 'package:gesco/documents/polices_pdf.dart';
import 'package:gesco/documents/styles_bulletin.dart';
import 'package:gesco/domain/calendrier.dart' show MethodeCalcul;
import 'package:pdf/pdf.dart';

import 'exemples.dart';
import 'pdf_bulletin_test.dart' show verifierPdf;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late PolicesPdf p;
  setUpAll(() => p = polices());

  Future<DocumentPdf> generer(List<Bulletin> bulletins) =>
      genererBulletinsPdf(bulletins, style: StyleBulletin.modeleGuineeStyle, polices: p);

  Bulletin avecLignes(List<LigneBulletin> lignes, {bool ponderee = true}) => Bulletin(
        type: TypeBulletin.mensuel,
        periodeLibelle: 'Novembre',
        anneeLibelle: '2025-2026',
        etablissementNom: 'École',
        classeNom: '9e A',
        eleveNom: 'DIALLO',
        elevePrenom: 'Aminata',
        matricule: '2026-0012',
        sexe: 'F',
        lignes: lignes,
        effectif: 10,
        ponderee: ponderee,
      );

  group('ligne TOTAUX (calculée à la main)', () {
    // Quatre matières :
    //  - A : coefficient 1, note 15,00
    //  - B : coefficient 2, note 10,00
    //  - C : coefficient 2, pas de note (absent) : ne compte pas, jamais zéro
    //  - D : coefficient 1, facultative, note 18,00 : n'entre pas dans la moyenne
    final lignes = [
      const LigneBulletin(matiere: 'A', coefficient: 100, note: 1500),
      const LigneBulletin(matiere: 'B', coefficient: 200, note: 1000),
      const LigneBulletin(matiere: 'C', coefficient: 200, statut: statutAbsent),
      const LigneBulletin(matiere: 'D', coefficient: 100, note: 1800, facultative: true),
    ];

    test('pondérée : somme des coefficients et total des points', () {
      final t = totauxGuinee(avecLignes(lignes));
      // Coefficients : 1 + 2 = 3 (C sans note, D facultative).
      expect(t.coefficients, 300);
      // Points : 15 × 1 + 10 × 2 = 35,00 ; et 35 / 3 = 11,67 = la moyenne du moteur.
      expect(t.points, 3500);
    });

    test('moyenne simple : tous les coefficients valent 1', () {
      final t = totauxGuinee(avecLignes(lignes, ponderee: false));
      // Coefficients : 1 + 1 = 2. Points : 15 + 10 = 25,00 ; 25 / 2 = 12,50.
      expect(t.coefficients, 200);
      expect(t.points, 2500);
    });

    test('aucune note : totaux à zéro, sans note comptée comme zéro', () {
      final t = totauxGuinee(avecLignes([
        const LigneBulletin(matiere: 'A', coefficient: 100),
        const LigneBulletin(matiere: 'B', coefficient: 200, statut: statutDispense),
      ]));
      expect(t.coefficients, 0);
      expect(t.points, 0);
    });

    test('un vrai zéro saisi compte', () {
      final t = totauxGuinee(avecLignes([
        const LigneBulletin(matiere: 'A', coefficient: 100, note: 0),
        const LigneBulletin(matiere: 'B', coefficient: 100, note: 1400),
      ]));
      expect(t.coefficients, 200);
      expect(t.points, 1400);
    });

    test('coefficient décimal : 1,5 × 12,00 = 18,00', () {
      final t = totauxGuinee(avecLignes([
        const LigneBulletin(matiere: 'A', coefficient: 150, note: 1200),
      ]));
      expect(t.coefficients, 150);
      expect(t.points, 1800);
    });
  });

  group('titres des bulletins', () {
    test('mensuel, composition, semestre, annuel', () {
      expect(bulletinGuinee().titreGuinee, 'BULLETIN DE NOTES MENSUEL');
      expect(
        bulletinGuinee(
          type: TypeBulletin.periodique,
          numeroPeriode: 1,
          methode: MethodeCalcul.compositions,
        ).titreGuinee,
        'BULLETIN DE COMPOSITION n° 1',
      );
      expect(
        bulletinGuinee(
          type: TypeBulletin.periodique,
          numeroPeriode: 2,
          methode: MethodeCalcul.semestresCompo,
        ).titreGuinee,
        'BULLETIN DU SEMESTRE 2',
      );
      expect(bulletinGuinee(type: TypeBulletin.annuel).titreGuinee, 'BULLETIN ANNUEL');
    });

    test('ancien calendrier (trimestres) : le titre habituel', () {
      final b = bulletinGuinee(
        type: TypeBulletin.periodique,
        periodeLibelle: 'Trimestre 1',
        numeroPeriode: 1,
        methode: MethodeCalcul.moyenneDesMois,
      );
      expect(b.titreGuinee, b.titre);
    });
  });

  group('couleur du tableau', () {
    test('lue depuis #RRGGBB, couleur d\'origine si l\'écriture est invalide', () {
      expect(couleurTableauGuinee('#C2258F'), const PdfColor.fromInt(0xFFC2258F));
      expect(couleurTableauGuinee(' #1f3a68 '), const PdfColor.fromInt(0xFF1F3A68));
      expect(couleurTableauGuinee('rouge'), const PdfColor.fromInt(0xFFC2258F));
      expect(couleurTableauGuinee(''), const PdfColor.fromInt(0xFFC2258F));
      expect(couleurTableauGuinee('#12345'), const PdfColor.fromInt(0xFFC2258F));
    });

    test('texte blanc sur une couleur foncée, noir sur une couleur claire', () {
      expect(texteSur(couleurTableauGuinee('#C2258F')), PdfColors.white);
      expect(texteSur(couleurTableauGuinee('#2B2F36')), PdfColors.white);
      expect(texteSur(couleurTableauGuinee('#FFF2A8')), const PdfColor.fromInt(0xFF000000));
    });
  });

  group('une page A4 par élève', () {
    void unePage(String nom, Bulletin b) {
      test(nom, () async {
        final pdf = await generer([b]);
        verifierPdf(pdf);
        expect(pdf.pages, 1);
      });
    }

    unePage('mensuel, les neuf matières du modèle', bulletinGuinee());
    unePage('mensuel vide (comme le modèle)', bulletinGuinee(avecNotes: false));
    unePage('mensuel avec absent et dispensé', bulletinGuinee(absents: true));
    unePage(
      'composition (maternelle, primaire)',
      bulletinGuinee(
        type: TypeBulletin.periodique,
        periodeLibelle: 'Compo 2 (mars)',
        numeroPeriode: 2,
        methode: MethodeCalcul.compositions,
        nbMatieres: 8,
      ),
    );
    unePage(
      'semestre 1 : trois mois et la composition',
      bulletinGuinee(
        type: TypeBulletin.periodique,
        periodeLibelle: 'Semestre 1',
        numeroPeriode: 1,
        colonnes: const ['Oct.', 'Nov.', 'Déc.', 'Compo 1\n(Janv.)'],
        absents: true,
      ),
    );
    unePage(
      'semestre 2 : quatre mois et la composition',
      bulletinGuinee(
        type: TypeBulletin.periodique,
        periodeLibelle: 'Semestre 2',
        numeroPeriode: 2,
        colonnes: const ['Févr.', 'Mars', 'Avr.', 'Mai', 'Compo 2\n(Juin)'],
        nbMatieres: 12,
      ),
    );
    unePage(
      'annuel : semestres et moyenne annuelle',
      bulletinGuinee(
        type: TypeBulletin.annuel,
        periodeLibelle: 'Année scolaire',
        colonnes: const ['Semestre 1', 'Semestre 2'],
      ),
    );
    unePage(
      'annuel du primaire : trois compositions',
      bulletinGuinee(
        type: TypeBulletin.annuel,
        periodeLibelle: 'Année scolaire',
        methode: MethodeCalcul.compositions,
        colonnes: const ['Compo 1 (décembre)', 'Compo 2 (mars)', 'Compo 3 (juin)'],
        nbMatieres: 10,
      ),
    );
    unePage('quinze matières', bulletinGuinee(nbMatieres: 15));
    unePage(
      'quinze matières, noms et appréciations longs',
      bulletinGuinee(nbMatieres: 15, texteLong: true),
    );
    unePage(
      'semestre : quinze matières, noms et appréciations longs',
      bulletinGuinee(
        type: TypeBulletin.periodique,
        periodeLibelle: 'Semestre 2',
        numeroPeriode: 2,
        colonnes: const ['Févr.', 'Mars', 'Avr.', 'Mai', 'Compo 2\n(Juin)'],
        nbMatieres: 15,
        texteLong: true,
      ),
    );
    unePage('trente matières : réduites pour tenir sur la page', bulletinGuinee(nbMatieres: 30));
    unePage('une seule matière', bulletinGuinee(nbMatieres: 1));
    unePage('classe sans matière', bulletinGuinee(nbMatieres: 0, avecNotes: false));
    unePage('sans image : silhouette et drapeau dessinés', bulletinGuinee(avecImages: false));
    unePage('moyenne simple (coefficients ignorés)', bulletinGuinee(ponderee: false));
    unePage('couleur claire : texte noir', bulletinGuinee(couleurTableau: '#FFF2A8'));
    unePage('couleur invalide : couleur d\'origine', bulletinGuinee(couleurTableau: 'bleu'));
    unePage(
      'caractères français et signes particuliers',
      bulletinGuinee(
        nom: 'ŒUVRE-ÇAÏDOU',
        prenom: 'Zoé-Éléonore « Æsha » – N\'Zérékoré',
        matricule: 'n° 2026/0012',
      ),
    );

    test('en-tête et pied vides : aucune erreur', () async {
      final b = bulletinGuinee();
      final vide = Bulletin(
        type: b.type,
        periodeLibelle: b.periodeLibelle,
        anneeLibelle: b.anneeLibelle,
        etablissementNom: '',
        classeNom: b.classeNom,
        eleveNom: b.eleveNom,
        elevePrenom: b.elevePrenom,
        matricule: b.matricule,
        sexe: b.sexe,
        lignes: b.lignes,
        effectif: b.effectif,
        titreSignataire: '',
      );
      final pdf = await generer([vide]);
      verifierPdf(pdf);
      expect(pdf.pages, 1);
    });

    test('images illisibles : ignorées sans faire échouer le document', () async {
      final b = bulletinGuinee();
      final abime = Bulletin(
        type: b.type,
        periodeLibelle: b.periodeLibelle,
        anneeLibelle: b.anneeLibelle,
        etablissementNom: b.etablissementNom,
        logo: Uint8List.fromList([1, 2, 3, 4]),
        drapeau: Uint8List.fromList([5, 5]),
        signature: Uint8List(0),
        cachet: Uint8List.fromList([9, 9, 9]),
        classeNom: b.classeNom,
        eleveNom: b.eleveNom,
        elevePrenom: b.elevePrenom,
        matricule: b.matricule,
        sexe: b.sexe,
        photo: Uint8List.fromList([0, 0, 0]),
        lignes: b.lignes,
        effectif: b.effectif,
      );
      final pdf = await generer([abime]);
      verifierPdf(pdf);
      expect(pdf.pages, 1);
    });

    test('drapeau choisi par l\'établissement', () async {
      final b = bulletinGuinee();
      final avecDrapeau = Bulletin(
        type: b.type,
        periodeLibelle: b.periodeLibelle,
        anneeLibelle: b.anneeLibelle,
        etablissementNom: b.etablissementNom,
        drapeau: image('logo_exemple.png'),
        classeNom: b.classeNom,
        eleveNom: b.eleveNom,
        elevePrenom: b.elevePrenom,
        matricule: b.matricule,
        sexe: b.sexe,
        lignes: b.lignes,
        effectif: b.effectif,
      );
      final pdf = await generer([avecDrapeau]);
      verifierPdf(pdf);
      expect(pdf.pages, 1);
    });
  });

  group('impression de toute la classe', () {
    test('une page par élève, quel que soit le type de bulletin', () async {
      for (final b in [
        bulletinGuinee(),
        bulletinGuinee(
          type: TypeBulletin.periodique,
          periodeLibelle: 'Semestre 1',
          numeroPeriode: 1,
          colonnes: const ['Oct.', 'Nov.', 'Déc.', 'Compo 1\n(Janv.)'],
        ),
        bulletinGuinee(
          type: TypeBulletin.annuel,
          periodeLibelle: 'Année scolaire',
          colonnes: const ['Semestre 1', 'Semestre 2'],
        ),
      ]) {
        final liste = [
          for (var i = 0; i < 6; i++)
            bulletinGuinee(
              type: b.type,
              periodeLibelle: b.periodeLibelle,
              numeroPeriode: b.numeroPeriode,
              colonnes: [for (final c in b.colonnes) c.titre],
              nom: 'ELEVE$i',
              matricule: '2026-00$i',
            ),
        ];
        final pdf = await generer(liste);
        verifierPdf(pdf);
        expect(pdf.pages, 6, reason: b.titreGuinee);
      }
    });

    test('quarante bulletins : un fichier de taille raisonnable', () async {
      final pdf = await generer([
        for (var i = 0; i < 40; i++) bulletinGuinee(nom: 'ELEVE$i', matricule: '2026-$i'),
      ]);
      verifierPdf(pdf);
      expect(pdf.pages, 40);
      expect(pdf.octets.length, lessThan(3 * 1024 * 1024));
    });

    test('aucun bulletin : erreur claire', () async {
      await expectLater(generer(const []), throwsA(isA<ArgumentError>()));
    });
  });
}
