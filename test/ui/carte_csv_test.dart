import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gesco/app/etat_app.dart';
import 'package:gesco/app/services.dart';
import 'package:gesco/app/session.dart';
import 'package:gesco/data/gesco_database.dart';
import 'package:gesco/data/modeles_donnees.dart';
import 'package:gesco/domain/modeles.dart';
import 'package:gesco/import_export/export_csv.dart';
import 'package:gesco/tableur/csv.dart';
import 'package:gesco/ui/excel/page_excel.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Carte « Export CSV » de la page Fichiers Excel.
///
/// Jeu de données : classe 10e A, matière Maths (coefficient 1), deux élèves
/// (BARRY, DIALLO) et une seule note : BARRY, Maths, novembre, 16.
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

  Future<void> demarrer(WidgetTester tester, {bool eleves = true, bool notes = true}) async {
    tester.view.physicalSize = const Size(1500, 3600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    ouverts.clear();
    dossier = Directory.systemTemp.createTempSync('gesco_csv_ui_');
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
      if (!notes) return;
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

  Future<void> choisirType(WidgetTester tester, String libelle) async {
    await tester.ensureVisible(find.byKey(const Key('csv_type')));
    await tester.tap(find.byKey(const Key('csv_type')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(libelle).last);
    await tester.pumpAndSettle();
  }

  Future<void> creer(WidgetTester tester) async {
    await tester.ensureVisible(find.byKey(const Key('csv_creer')));
    await tester.tap(find.byKey(const Key('csv_creer')));
    await tester.pump();
  }

  String texte(WidgetTester tester, String cle) =>
      tester.widget<Text>(find.byKey(Key(cle))).data!;

  List<File> fichiers(Directory d, String extension) => [
        for (final f in d.listSync())
          if (f is File && f.path.endsWith('.$extension')) f,
      ];

  testWidgets('la carte est proposée à côté des exports habituels', (tester) async {
    await demarrer(tester);
    await attendre(tester, find.byKey(const Key('csv_creer')));
    expect(find.byKey(const Key('carte_csv')), findsOneWidget);
    expect(find.text('Export CSV'), findsOneWidget);
    expect(texte(tester, 'csv_description'), contains('virgule'));
    expect(texte(tester, 'csv_type_description'), TypeCsv.eleves.description);
    expect(find.byKey(const Key('csv_resultat')), findsNothing);
    expect(find.byKey(const Key('excel_creer')), findsOneWidget);
    expect(find.byKey(const Key('echange_creer')), findsOneWidget);
    await fin(tester);
  });

  testWidgets('élèves : un fichier CSV créé, relu et annoncé', (tester) async {
    await demarrer(tester);
    await attendre(tester, find.byKey(const Key('csv_creer')));
    await creer(tester);
    await attendre(tester, find.byKey(const Key('csv_resultat')));

    final csv = fichiers(dossier, 'csv');
    expect(csv, hasLength(1));
    expect(csv.single.path, contains('Eleves_2026-2027_20261122-103015'));
    final octets = csv.single.readAsBytesSync();
    expect(octets.sublist(0, 3), bomUtf8);
    final lu = lireCsv(octets);
    expect(lu.nbLignes, 3, reason: 'noms des colonnes + 2 élèves');
    final colonnes = [for (final c in lu.lignes.first) c.texte];
    expect(lu.cellule(1, colonnes.indexOf('matricule')).texte, '2026-0001');
    expect(lu.cellule(1, colonnes.indexOf('nom')).texte, 'BARRY');
    expect(lu.cellule(2, colonnes.indexOf('classe')).texte, '10e A');

    expect(texte(tester, 'csv_resultat_titre'), 'Fichier CSV créé : Élèves, 2 lignes.');
    expect(tester.widget<SelectableText>(find.byKey(const Key('csv_fichier_0'))).data, csv.single.path);
    expect(find.byKey(const Key('csv_non_ouvert')), findsNothing);
    await tester.ensureVisible(find.byKey(const Key('csv_ouvrir_fichier')));
    await tester.tap(find.byKey(const Key('csv_ouvrir_fichier')));
    await tester.pump();
    expect(ouverts.last, csv.single.path);
    await tester.ensureVisible(find.byKey(const Key('csv_ouvrir_dossier')));
    await tester.tap(find.byKey(const Key('csv_ouvrir_dossier')));
    await tester.pump();
    expect(ouverts.last, dossier.path);
    await fin(tester);
  });

  testWidgets('notes : la description suit le choix, la note s\'écrit avec une virgule',
      (tester) async {
    await demarrer(tester);
    await attendre(tester, find.byKey(const Key('csv_creer')));
    await choisirType(tester, 'Notes');
    expect(texte(tester, 'csv_type_description'), TypeCsv.notes.description);
    await creer(tester);
    await attendre(tester, find.byKey(const Key('csv_resultat')));

    expect(texte(tester, 'csv_resultat_titre'), 'Fichier CSV créé : Notes, 1 ligne.');
    final csv = fichiers(dossier, 'csv');
    expect(csv, hasLength(1));
    expect(csv.single.path, contains('Notes_2026-2027'));
    final lu = lireCsv(csv.single.readAsBytesSync());
    expect(lu.nbLignes, 2);
    final colonnes = [for (final c in lu.lignes.first) c.texte];
    expect(lu.cellule(1, colonnes.indexOf('note_sur_20')).texte, '16,00');
    expect(lu.cellule(1, colonnes.indexOf('matricule')).texte, '2026-0001');
    await fin(tester);
  });

  testWidgets('année complète : un dossier de neuf fichiers et un LISEZ-MOI', (tester) async {
    await demarrer(tester);
    await attendre(tester, find.byKey(const Key('csv_creer')));
    await choisirType(tester, 'Année complète (toutes les tables)');
    await creer(tester);
    await attendre(tester, find.byKey(const Key('csv_resultat')));

    final sous = dossier.listSync().whereType<Directory>().toList();
    expect(sous, hasLength(1));
    expect(sous.single.path, contains('Export_CSV_annee_complete_2026-2027_20261122-103015'));
    final csv = fichiers(sous.single, 'csv');
    expect(csv, hasLength(9));
    expect(fichiers(sous.single, 'txt'), hasLength(1));
    var total = 0;
    for (final f in csv) {
      total += lireCsv(f.readAsBytesSync()).nbLignes - 1;
    }
    expect(texte(tester, 'csv_resultat_titre'), 'Dossier créé : 9 fichiers CSV, $total lignes au total.');
    expect(find.byKey(const Key('csv_ouvrir_fichier')), findsNothing,
        reason: 'plusieurs fichiers : seul le dossier est proposé');
    await tester.ensureVisible(find.byKey(const Key('csv_ouvrir_dossier')));
    await tester.tap(find.byKey(const Key('csv_ouvrir_dossier')));
    await tester.pump();
    expect(ouverts.last, sous.single.path);
    await fin(tester);
  });

  testWidgets('aucune note : « rien à exporter », aucun fichier', (tester) async {
    await demarrer(tester, notes: false);
    await attendre(tester, find.byKey(const Key('csv_creer')));
    await choisirType(tester, 'Notes');
    await creer(tester);
    await attendre(tester, find.textContaining('Rien à exporter'));
    expect(find.byKey(const Key('csv_resultat')), findsNothing);
    expect(dossier.listSync(), isEmpty);
    await fin(tester);
  });

  testWidgets('aucun élève : message clair, aucun fichier', (tester) async {
    await demarrer(tester, eleves: false);
    await attendre(tester, find.byKey(const Key('csv_creer')));
    await creer(tester);
    await attendre(tester, find.textContaining('Aucun élève'));
    expect(find.byKey(const Key('csv_resultat')), findsNothing);
    expect(dossier.listSync(), isEmpty);
    await fin(tester);
  });
}
