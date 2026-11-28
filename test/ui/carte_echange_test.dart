import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gesco/app/etat_app.dart';
import 'package:gesco/app/services.dart';
import 'package:gesco/app/session.dart';
import 'package:gesco/data/gesco_database.dart';
import 'package:gesco/data/modeles_donnees.dart';
import 'package:gesco/domain/modeles.dart';
import 'package:gesco/import_export/export_base_externe.dart';
import 'package:gesco/tableur/xlsx.dart';
import 'package:gesco/ui/excel/page_excel.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Carte « Échange avec une autre base de données » de la page Fichiers Excel.
void main() {
  sqfliteFfiInit();

  late GescoDatabase gdb;
  late EtatApp etat;
  late Directory dossier;
  final ouverts = <String>[];

  Future<bool> ouvreur(String chemin) async {
    ouverts.add(chemin);
    return true;
  }

  Future<void> demarrer(WidgetTester tester, {bool eleves = true}) async {
    tester.view.physicalSize = const Size(1500, 2800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    ouverts.clear();
    dossier = Directory.systemTemp.createTempSync('gesco_echange_ui_');
    addTearDown(() {
      if (dossier.existsSync()) dossier.deleteSync(recursive: true);
    });

    gdb = (await tester.runAsync(() => GescoDatabase.ouvrir(
          fabrique: databaseFactoryFfi,
          chemin: inMemoryDatabasePath,
        )))!;
    final services = Services(gdb, session: Session.sansControle(), iterations: 2);
    await tester.runAsync(() async {
      await services.etablissements.enregistrer(const Etablissement(nom: 'Groupe Scolaire Test'));
      final annee = (await services.annees.creer('2026-2027', activer: true)).id;
      final classe = (await services.classes.creer(anneeId: annee, nom: '10e A', niveauCode: 10)).id;
      final maths = (await services.matieres.ajouter(classeId: classe, nom: 'Maths', coefficient: 100)).id;
      if (!eleves) return;
      final barry = await services.eleves.inscrire(
        const Eleve(matricule: '2026-0001', nom: 'BARRY', prenom: 'Mamadou', sexe: 'M'),
        anneeId: annee,
        classeId: classe,
      );
      await services.eleves.inscrire(
        const Eleve(matricule: '2026-0002', nom: 'DIALLO', prenom: 'Aminata', sexe: 'F'),
        anneeId: annee,
        classeId: classe,
      );
      await services.notes.enregistrer(
        inscriptionId: barry,
        matiereId: maths,
        mois: 11,
        saisie: const Saisie.valeur(1600),
      );
    });
    etat = EtatApp(services, chemin: 'en mémoire');
    await tester.runAsync(() => etat.charger());

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: etat,
            builder: (context, _) => PageExcel(
              etat: etat,
              allerAuxParametres: () {},
              ouvreur: ouvreur,
              dossier: dossier,
              maintenant: () => DateTime(2026, 11, 22, 10, 30, 15),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> attendre(WidgetTester tester, Finder f, {int essais = 100}) async {
    for (var i = 0; i < essais; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 100));
      if (f.evaluate().isNotEmpty) return;
    }
    fail('Élément introuvable : $f');
  }

  Future<void> fin(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() => gdb.fermer());
  }

  List<File> fichiers(String extension) => [
        for (final f in dossier.listSync())
          if (f is File && f.path.endsWith('.$extension')) f,
      ];

  bool coche(WidgetTester tester, String cle) =>
      tester.widget<CheckboxListTile>(find.byKey(Key(cle))).value ?? false;

  testWidgets('la carte est proposée avec les deux options cochées', (tester) async {
    await demarrer(tester);
    await attendre(tester, find.byKey(const Key('echange_creer')));
    expect(find.byKey(const Key('carte_echange')), findsOneWidget);
    expect(find.text('Échange avec une autre base de données'), findsOneWidget);
    expect(coche(tester, 'echange_json'), isTrue);
    expect(coche(tester, 'echange_matieres'), isTrue);
    // Les exports Excel habituels restent là.
    expect(find.byKey(const Key('excel_creer')), findsOneWidget);
    expect(find.byKey(const Key('excel_resultat')), findsNothing);
    await fin(tester);
  });

  testWidgets('créer : classeur et JSON enregistrés, relus et annoncés', (tester) async {
    await demarrer(tester);
    await attendre(tester, find.byKey(const Key('echange_creer')));
    await tester.tap(find.byKey(const Key('echange_creer')));
    await tester.pump();
    await attendre(tester, find.byKey(const Key('echange_resultat')));

    final xlsx = fichiers('xlsx');
    final json = fichiers('json');
    expect(xlsx, hasLength(1));
    expect(json, hasLength(1));
    expect(xlsx.single.path, contains('Echange_base_de_donnees_2026-2027'));

    final classeur = lireClasseur(xlsx.single.readAsBytesSync());
    expect(classeur.feuilles.first.nom, feuilleLisezMoi);
    expect(classeur.feuilles, hasLength(10));
    var total = 0;
    for (final f in classeur.feuilles.skip(1)) {
      total += f.nbLignes - 1;
    }
    final titre = tester.widget<Text>(find.byKey(const Key('echange_resultat_titre'))).data!;
    expect(titre, 'Fichiers créés : 9 tables, $total lignes au total.');

    final eleves = classeur.feuille('eleves')!;
    expect(eleves.nbLignes, 3, reason: 'titres + 2 élèves');
    final lu = jsonDecode(utf8.decode(json.single.readAsBytesSync())) as Map<String, dynamic>;
    expect(lu['format'], identifiantFormatEchange);
    final notes = (lu['tables'] as Map)['notes'] as Map;
    expect((notes['lignes'] as List), hasLength(1));

    expect(
      tester.widget<SelectableText>(find.byKey(const Key('echange_fichier_0'))).data,
      xlsx.single.path,
    );
    expect(
      tester.widget<SelectableText>(find.byKey(const Key('echange_fichier_1'))).data,
      json.single.path,
    );
    expect(find.byKey(const Key('echange_ouvrir_fichier')), findsNothing,
        reason: 'deux fichiers : seul le dossier est proposé');
    await tester.tap(find.byKey(const Key('echange_ouvrir_dossier')));
    await tester.pump();
    expect(ouverts.last, dossier.path);
    await fin(tester);
  });

  testWidgets('sans JSON ni détail par matière : un seul fichier, table vide', (tester) async {
    await demarrer(tester);
    await attendre(tester, find.byKey(const Key('echange_creer')));
    await tester.tap(find.byKey(const Key('echange_json')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('echange_matieres')));
    await tester.pump();
    expect(coche(tester, 'echange_json'), isFalse);
    expect(coche(tester, 'echange_matieres'), isFalse);

    await tester.tap(find.byKey(const Key('echange_creer')));
    await tester.pump();
    await attendre(tester, find.byKey(const Key('echange_resultat')));

    expect(fichiers('json'), isEmpty);
    final xlsx = fichiers('xlsx');
    expect(xlsx, hasLength(1));
    final classeur = lireClasseur(xlsx.single.readAsBytesSync());
    expect(classeur.feuille('moyennes_matieres')!.nbLignes, 1, reason: 'seulement les titres');
    expect(classeur.feuille('moyennes')!.nbLignes, greaterThan(1));
    expect(find.byKey(const Key('echange_fichier_1')), findsNothing);
    expect(find.byKey(const Key('echange_ouvrir_fichier')), findsOneWidget);
    await fin(tester);
  });

  testWidgets('aucun élève : message clair, aucun fichier', (tester) async {
    await demarrer(tester, eleves: false);
    await attendre(tester, find.byKey(const Key('echange_creer')));
    await tester.tap(find.byKey(const Key('echange_creer')));
    await tester.pump();
    await attendre(tester, find.textContaining('Aucun élève'));
    expect(find.byKey(const Key('echange_resultat')), findsNothing);
    expect(dossier.existsSync() ? dossier.listSync() : const [], isEmpty);
    await fin(tester);
  });
}
