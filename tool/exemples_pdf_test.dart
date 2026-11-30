// Produit des PDF d'exemple (bulletins) dans `captures/`.
//
// Sert à relire la mise en page sans lancer l'application : la CI convertit
// ces PDF en images et les publie sur la branche « captures ».
//
// Lancer :  flutter test tool/exemples_pdf_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gesco/documents/modele_bulletin.dart';
import 'package:gesco/documents/modele_classement.dart';
import 'package:gesco/documents/modele_fiche_notes.dart';
import 'package:gesco/documents/pdf_bulletin.dart';
import 'package:gesco/documents/pdf_classement.dart';
import 'package:gesco/documents/pdf_fiche_notes.dart';
import 'package:gesco/documents/styles_bulletin.dart';
import 'package:gesco/domain/calendrier.dart' show MethodeCalcul;

import '../test/documents/exemples.dart';

void main() {
  test('PDF d\'exemple', () async {
    final dossier = Directory('captures')..createSync(recursive: true);
    final p = polices();

    Future<void> ecrire(String nom, List<Bulletin> bulletins, StyleBulletin style) async {
      final pdf = await genererBulletinsPdf(bulletins, style: style, polices: p);
      File('${dossier.path}/$nom.pdf').writeAsBytesSync(pdf.octets);
      // ignore: avoid_print
      print('PDF $nom : ${pdf.pages} page(s), ${pdf.octets.length} octets');
    }

    for (final style in StyleBulletin.tous) {
      await ecrire('bulletin_${style.id}', [bulletinExemple()], style);
    }
    const classique = StyleBulletin.classiqueBleu;
    await ecrire('bulletin_20_matieres',
        [bulletinExemple(nbMatieres: 20, avecAppreciationsMatieres: false)], classique);
    await ecrire('bulletin_30_matieres', [bulletinExemple(nbMatieres: 30)], classique);
    await ecrire(
        'bulletin_annuel',
        [bulletinExemple(type: TypeBulletin.annuel, periodeLibelle: 'Année scolaire')],
        StyleBulletin.bleuEtOr);
    await ecrire(
        'bulletin_mensuel',
        [bulletinExemple(type: TypeBulletin.mensuel, periodeLibelle: 'Novembre', nbMatieres: 8)],
        StyleBulletin.vertSauge);
    await ecrire(
        'bulletin_sans_notes',
        [bulletinExemple(avecMoyenne: false, avecImages: false, avecAppreciationsMatieres: false)],
        StyleBulletin.minimalisteNoirBlanc);
    await ecrire(
        'classe_complete',
        [
          for (var i = 0; i < 5; i++)
            bulletinExemple(nom: 'ELEVE$i', prenom: 'Prénom$i', matricule: '2026-001$i'),
        ],
        StyleBulletin.couleursGuineennes);

    // Bulletins « Modèle Guinée » : mêmes matières et mêmes établissements que le
    // modèle (docs/modele_bulletin_mensuel.jpg), pour les comparer à l'image.
    const guinee = StyleBulletin.modeleGuineeStyle;
    const colonnesS1 = ['Oct.', 'Nov.', 'Déc.', 'Compo 1\n(Janv.)'];
    const colonnesS2 = ['Févr.', 'Mars', 'Avr.', 'Mai', 'Compo 2\n(Juin)'];
    await ecrire('guinee_mensuel', [bulletinGuinee()], guinee);
    await ecrire('guinee_mensuel_vide', [bulletinGuinee(avecNotes: false)], guinee);
    await ecrire('guinee_mensuel_abs', [bulletinGuinee(absents: true)], guinee);
    await ecrire(
        'guinee_composition',
        [
          bulletinGuinee(
            type: TypeBulletin.periodique,
            periodeLibelle: 'Compo 2 (mars)',
            numeroPeriode: 2,
            methode: MethodeCalcul.compositions,
            nbMatieres: 8,
          ),
        ],
        guinee);
    await ecrire(
        'guinee_semestre1',
        [
          bulletinGuinee(
            type: TypeBulletin.periodique,
            periodeLibelle: 'Semestre 1',
            numeroPeriode: 1,
            colonnes: colonnesS1,
            absents: true,
          ),
        ],
        guinee);
    // Coefficient de Mathématique (rang 1) modifié en cours de période : astérisque
    // et note de bas de tableau, dans le Modèle Guinée puis dans un style classique.
    final coefficientVarie = bulletinGuinee(
      type: TypeBulletin.periodique,
      periodeLibelle: 'Semestre 1',
      numeroPeriode: 1,
      colonnes: colonnesS1,
      coefficientsVariables: const {1},
    );
    await ecrire('guinee_coefficient_varie', [coefficientVarie], guinee);
    await ecrire('bulletin_coefficient_varie', [coefficientVarie], classique);
    await ecrire(
        'guinee_semestre2',
        [
          bulletinGuinee(
            type: TypeBulletin.periodique,
            periodeLibelle: 'Semestre 2',
            numeroPeriode: 2,
            colonnes: colonnesS2,
            nbMatieres: 12,
          ),
        ],
        guinee);
    await ecrire(
        'guinee_annuel',
        [
          bulletinGuinee(
            type: TypeBulletin.annuel,
            periodeLibelle: 'Année scolaire',
            colonnes: const ['Semestre 1', 'Semestre 2'],
          ),
        ],
        guinee);
    await ecrire(
        'guinee_annuel_primaire',
        [
          bulletinGuinee(
            type: TypeBulletin.annuel,
            periodeLibelle: 'Année scolaire',
            methode: MethodeCalcul.compositions,
            colonnes: const ['Compo 1 (décembre)', 'Compo 2 (mars)', 'Compo 3 (juin)'],
            nbMatieres: 10,
          ),
        ],
        guinee);
    await ecrire('guinee_15_matieres_longues',
        [bulletinGuinee(nbMatieres: 15, texteLong: true)], guinee);
    await ecrire('guinee_30_matieres', [bulletinGuinee(nbMatieres: 30)], guinee);
    await ecrire('guinee_sans_images', [bulletinGuinee(avecImages: false)], guinee);
    await ecrire(
        'guinee_classe',
        [
          for (var i = 0; i < 5; i++)
            bulletinGuinee(nom: 'ELEVE$i', prenom: 'Prénom$i', matricule: '2026-001$i'),
        ],
        guinee);

    Future<void> ecrireClassement(String nom, DocumentClassement d, StyleBulletin style) async {
      final pdf = await genererClassementPdf(d, style: style, polices: p);
      File('${dossier.path}/$nom.pdf').writeAsBytesSync(pdf.octets);
      // ignore: avoid_print
      print('PDF $nom : ${pdf.pages} page(s), ${pdf.octets.length} octets');
    }

    Future<void> ecrireFiches(String nom, List<FicheNotes> fiches, StyleBulletin style) async {
      final pdf = await genererFichesNotesPdf(fiches, style: style, polices: p);
      File('${dossier.path}/$nom.pdf').writeAsBytesSync(pdf.octets);
      // ignore: avoid_print
      print('PDF $nom : ${pdf.pages} page(s), ${pdf.octets.length} octets');
    }

    await ecrireFiches('fiche_notes', [ficheNotesExemple(nbEleves: 30)], classique);
    await ecrireFiches(
        'fiche_notes_paysage',
        [
          ficheNotesExemple(
            nbEleves: 24,
            intitules: ['Interro 1', 'Interro 2', 'Devoir 1', 'Devoir 2', 'Compo', 'Oral', 'TP', 'Bonus'],
            avecSexe: true,
          ),
        ],
        StyleBulletin.vertSauge);
    await ecrireFiches(
        'fiche_notes_liste_classe',
        [ficheNotesExemple(nbEleves: 28, matiere: null, intitules: const [], avecSexe: true)],
        StyleBulletin.couleursGuineennes);
    await ecrireFiches(
        'fiche_notes_evaluation',
        [
          ficheNotesExemple(
            nbEleves: 26,
            intitules: ['Devoir n° 2'],
            enseignant: '',
          ),
        ],
        StyleBulletin.bleuEtOr);

    await ecrireClassement('classement_general', classementExemple(), classique);
    await ecrireClassement('classement_40_eleves', classementExemple(nbEleves: 40),
        StyleBulletin.moderneAnthracite);
    await ecrireClassement(
        'resultats_annuels', classementExemple(annuel: true), StyleBulletin.violet);
    await ecrireClassement('classement_matiere',
        classementExemple(parMatiere: true, avecStats: false), StyleBulletin.elegantRose);
  });
}
