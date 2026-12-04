import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gesco/platform/fichiers_systeme.dart';
import 'package:gesco/platform/impression.dart';
import 'package:gesco/platform/plateforme.dart';
import 'package:gesco/ui/commun/actions_fichier.dart';
import 'package:gesco/ui/commun/apercu_pdf.dart';
import 'package:gesco/ui/excel/resultat_fichiers.dart';
import 'package:path/path.dart' as p;

/// Image PNG d'un pixel : sert de « page » à l'aperçu.
final Uint8List _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

class _ImpressionFausse implements ServiceImpression {
  _ImpressionFausse({this.pages = 2, this.disponible = true, this.envoye = true, this.erreurPages});

  final int pages;
  final bool disponible;
  final bool envoye;
  final Object? erreurPages;
  final List<(Uint8List, String)> impressions = [];

  @override
  Future<bool> apercuDisponible() async => disponible;

  @override
  Future<bool> imprimer(Uint8List pdf, String nom) async {
    impressions.add((pdf, nom));
    return envoye;
  }

  @override
  Stream<Uint8List> pagesApercu(Uint8List pdf, {double dpi = 110}) async* {
    for (var i = 0; i < pages; i++) {
      yield _png;
    }
    if (erreurPages != null) throw erreurPages!;
  }
}

void main() {
  late Directory dossier;
  late File pdf;
  late Plateforme ancienne;

  setUp(() {
    dossier = Directory.systemTemp.createTempSync('gesco_apercu_');
    pdf = File(p.join(dossier.path, 'Bulletin_10e_A.pdf'))..writeAsBytesSync([37, 80, 68, 70, 45]);
    ancienne = Plateforme.courante;
  });
  tearDown(() {
    Plateforme.courante = ancienne;
    dossier.deleteSync(recursive: true);
  });

  Future<void> attendre(WidgetTester tester, Finder f) async {
    for (var i = 0; i < 50; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 50));
      if (f.evaluate().isNotEmpty) return;
    }
    fail('Élément introuvable : $f');
  }

  Future<void> afficher(
    WidgetTester tester, {
    required ServiceImpression impression,
    FichiersSysteme? fichiers,
    String? chemin,
    Size taille = const Size(800, 1200),
  }) async {
    tester.view.physicalSize = taille;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: PageApercuPdf(
          chemin: chemin ?? pdf.path,
          titre: 'Bulletins 10e A',
          impression: impression,
          fichiers: fichiers,
        ),
      ),
    );
  }

  testWidgets('affiche chaque page du PDF enregistré, dans l\'ordre', (tester) async {
    final impression = _ImpressionFausse(pages: 3);
    await afficher(tester, impression: impression);
    await attendre(tester, find.byKey(const Key('apercu_page_0')));
    // Les images sont décodées : chaque page prend toute la largeur.
    for (var i = 0; i < 50 && tester.getSize(find.byKey(const Key('apercu_page_0'))).height < 100; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byKey(const Key('apercu_page_0')), findsOneWidget);
    expect(find.text('Aperçu · Bulletins 10e A'), findsOneWidget);

    // La liste ne construit que les pages proches de l'écran : on descend
    // jusqu'à la troisième.
    await tester.scrollUntilVisible(
      find.byKey(const Key('apercu_page_2')),
      500,
      scrollable: find.descendant(
        of: find.byKey(const Key('apercu_pages')),
        matching: find.byType(Scrollable),
      ),
    );
    expect(find.byKey(const Key('apercu_page_2')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('« Imprimer » envoie exactement le fichier enregistré à l\'impression',
      (tester) async {
    final impression = _ImpressionFausse();
    await afficher(tester, impression: impression);
    await attendre(tester, find.byKey(const Key('apercu_page_0')));

    await tester.tap(find.byKey(const Key('apercu_imprimer')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(impression.impressions, hasLength(1));
    expect(impression.impressions.single.$1, [37, 80, 68, 70, 45]);
    expect(impression.impressions.single.$2, 'Bulletins 10e A');
    expect(find.text('Document envoyé à l\'impression.'), findsOneWidget);
  });

  testWidgets('impression annulée : le message le dit', (tester) async {
    final impression = _ImpressionFausse(envoye: false);
    await afficher(tester, impression: impression);
    await attendre(tester, find.byKey(const Key('apercu_page_0')));
    await tester.tap(find.byKey(const Key('apercu_imprimer')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Impression annulée.'), findsOneWidget);
    expect(find.text('Document envoyé à l\'impression.'), findsNothing);
  });

  testWidgets('aperçu indisponible : message clair et impression toujours possible',
      (tester) async {
    final impression = _ImpressionFausse(disponible: false);
    await afficher(tester, impression: impression);
    await attendre(tester, find.byKey(const Key('apercu_indisponible')));
    expect(find.byKey(const Key('apercu_page_0')), findsNothing);
    final bouton = tester.widget<FilledButton>(find.byKey(const Key('apercu_imprimer')));
    expect(bouton.onPressed, isNotNull);
    await tester.tap(find.byKey(const Key('apercu_imprimer')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(impression.impressions, hasLength(1));
  });

  testWidgets('fichier introuvable : message d\'erreur, impression désactivée', (tester) async {
    final impression = _ImpressionFausse();
    await afficher(tester, impression: impression, chemin: p.join(dossier.path, 'absent.pdf'));
    await attendre(tester, find.byKey(const Key('apercu_erreur')));
    expect(find.textContaining('absent.pdf'), findsOneWidget);
    final bouton = tester.widget<FilledButton>(find.byKey(const Key('apercu_imprimer')));
    expect(bouton.onPressed, isNull);
    expect(impression.impressions, isEmpty);
  });

  testWidgets('erreur en cours d\'affichage : le message d\'erreur remplace l\'aperçu',
      (tester) async {
    final impression = _ImpressionFausse(pages: 1, erreurPages: StateError('panne'));
    await afficher(tester, impression: impression);
    await attendre(tester, find.byKey(const Key('apercu_erreur')));
    expect(find.textContaining('panne'), findsOneWidget);
  });

  testWidgets('sur PC, pas de bouton « Partager »', (tester) async {
    Plateforme.simuler(SystemeHote.windows);
    await afficher(tester, impression: _ImpressionFausse());
    await attendre(tester, find.byKey(const Key('apercu_page_0')));
    expect(find.byKey(const Key('apercu_partager')), findsNothing);
  });

  testWidgets('sur téléphone, « Partager » ouvre la feuille de partage pour le même fichier',
      (tester) async {
    Plateforme.simuler(SystemeHote.android);
    final partages = <(String, String?)>[];
    final fichiers = FichiersSysteme(
      plateforme: const Plateforme(SystemeHote.android),
      partagerParPlugin: (chemin, titre) async => partages.add((chemin, titre)),
    );
    await afficher(
      tester,
      impression: _ImpressionFausse(),
      fichiers: fichiers,
      taille: const Size(360, 780),
    );
    await attendre(tester, find.byKey(const Key('apercu_page_0')));
    await tester.tap(find.byKey(const Key('apercu_partager')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(partages, [(pdf.path, 'Bulletins 10e A')]);
    expect(tester.takeException(), isNull);
  });

  group('Boutons de fichier', () {
    Future<void> afficherBoutons(WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                BoutonPartager(key: const Key('b_partager'), chemin: pdf.path),
                BoutonApercuImpression(key: const Key('b_apercu'), chemin: pdf.path),
              ],
            ),
          ),
        ),
      );
    }

    testWidgets('sur PC : « Aperçu et impression » seul', (tester) async {
      Plateforme.simuler(SystemeHote.windows);
      await afficherBoutons(tester);
      expect(find.text('Aperçu et impression'), findsOneWidget);
      expect(find.text('Partager'), findsNothing);
    });

    testWidgets('sur Android : « Partager » apparaît aussi', (tester) async {
      Plateforme.simuler(SystemeHote.android);
      await afficherBoutons(tester);
      expect(find.text('Aperçu et impression'), findsOneWidget);
      expect(find.text('Partager'), findsOneWidget);
    });
  });

  group('Carte « fichier créé »', () {
    Future<void> afficherCarte(WidgetTester tester) async {
      tester.view.physicalSize = const Size(400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: CarteProduit(
                produit: ProduitExcel(titre: 'Fichier créé', chemins: [pdf.path]),
                ouvrir: (_) async => true,
                dossier: dossier.path,
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('sur PC : ouvrir le fichier et ouvrir le dossier, pas de partage',
        (tester) async {
      Plateforme.simuler(SystemeHote.windows);
      await afficherCarte(tester);
      expect(find.byKey(const Key('excel_ouvrir_fichier')), findsOneWidget);
      expect(find.byKey(const Key('excel_ouvrir_dossier')), findsOneWidget);
      expect(find.byKey(const Key('excel_partager_fichier')), findsNothing);
    });

    testWidgets('sur Android : partager à la place du dossier, qu\'un téléphone ne peut pas ouvrir',
        (tester) async {
      Plateforme.simuler(SystemeHote.android);
      await afficherCarte(tester);
      expect(find.byKey(const Key('excel_ouvrir_fichier')), findsOneWidget);
      expect(find.byKey(const Key('excel_partager_fichier')), findsOneWidget);
      expect(find.byKey(const Key('excel_ouvrir_dossier')), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
