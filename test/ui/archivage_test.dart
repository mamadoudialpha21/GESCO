import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart' hide Evaluation;
import 'package:gesco/app/etat_app.dart';
import 'package:gesco/app/services.dart';
import 'package:gesco/app/session.dart';
import 'package:gesco/data/gesco_database.dart';
import 'package:gesco/data/modeles_donnees.dart';
import 'package:gesco/domain/modeles.dart';
import 'package:gesco/domain/periodes.dart';
import 'package:gesco/ui/parametres/onglet_classes_matieres.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Archivage des classes et des matières dans Paramètres > Classes et matières.
///
/// Classes « 8e A » (Maths et Français, un élève) et « 8e B ».
void main() {
  sqfliteFfiInit();

  late GescoDatabase gdb;
  late EtatApp etat;
  late int annee;
  late int classeId;
  late int mathsId;

  Future<void> demarrer(
    WidgetTester tester, {
    Future<void> Function(Services s, int inscriptionId)? prealable,
  }) async {
    tester.view.physicalSize = const Size(1500, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    gdb = (await tester.runAsync(() => GescoDatabase.ouvrir(
          fabrique: databaseFactoryFfi,
          chemin: inMemoryDatabasePath,
        )))!;
    final services = Services(gdb, session: Session.sansControle(), iterations: 2);
    await tester.runAsync(() async {
      annee = (await services.annees.creer('2026-2027', activer: true)).id;
      classeId = (await services.classes.creer(anneeId: annee, nom: '8e A', niveauCode: 8)).id;
      await services.classes.creer(anneeId: annee, nom: '8e B', niveauCode: 8);
      mathsId = (await services.matieres.ajouter(
        classeId: classeId,
        nom: 'Maths',
        coefficient: 200,
      ))
          .id;
      await services.matieres.ajouter(classeId: classeId, nom: 'Français', coefficient: 200);
      final insc = await services.eleves.inscrire(
        Eleve(matricule: '2026-0008', nom: 'BARRY', prenom: 'Oumou', sexe: 'F'),
        anneeId: annee,
        classeId: classeId,
      );
      if (prealable != null) await prealable(services, insc);
    });
    etat = EtatApp(services, chemin: 'en mémoire');
    await tester.runAsync(() => etat.charger());
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: etat,
            builder: (context, _) => OngletClassesMatieres(etat: etat),
          ),
        ),
      ),
    );
  }

  Future<void> attendre(WidgetTester tester, Finder f, {int essais = 80}) async {
    for (var i = 0; i < essais; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 100));
      if (f.evaluate().isNotEmpty) return;
    }
    fail('Élément introuvable : $f');
  }

  Future<void> attendreAbsent(WidgetTester tester, Finder f, {int essais = 80}) async {
    for (var i = 0; i < essais; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 100));
      if (f.evaluate().isEmpty) return;
    }
    fail('Élément toujours présent : $f');
  }

  Future<void> fin(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() => gdb.fermer());
  }

  final chipClasses = find.byKey(const Key('filtre_classes_archivees'));
  final chipMatieres = find.byKey(const Key('filtre_matieres_archivees'));
  final choixMois = find.byKey(const Key('archivage_a_partir_du_mois'));
  final boutonArchiver = find.widgetWithText(FilledButton, 'Archiver');

  Future<MatiereClasse> maths(WidgetTester tester) async => (await tester.runAsync(
          () async => (await etat.services.matieres.lister(classeId)).firstWhere(
                (m) => m.id == mathsId,
              )))!;

  /// Ouvre le menu « Actions » de la première classe affichée et choisit [action].
  Future<void> actionClasse(WidgetTester tester, String action) async {
    await tester.tap(find.byTooltip('Actions').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text(action));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('une classe archivée disparaît de la liste, reste consultable et se restaure',
      (tester) async {
    await demarrer(tester);
    await attendre(tester, find.text('8e A'));
    expect(find.text('8e B'), findsOneWidget);
    expect(chipClasses, findsNothing, reason: 'aucune classe archivée : pas de filtre');

    // Archivage avec confirmation.
    await actionClasse(tester, 'Archiver');
    await attendre(tester, find.text('Archiver la classe'));
    await tester.tap(boutonArchiver);
    await tester.pump();
    await attendreAbsent(tester, find.text('8e A'));
    expect(find.text('8e B'), findsOneWidget);
    await attendre(tester, chipClasses);
    expect(find.text('Classes archivées (1)'), findsOneWidget);
    expect(find.text('Classe « 8e A » archivée.'), findsOneWidget);

    // Rien n'est perdu : la classe garde son élève et ses matières.
    final archivees = (await tester.runAsync(
        () => etat.services.classes.lister(annee, inclureArchivees: true)))!;
    final a = archivees.firstWhere((r) => r.classe.nom == '8e A');
    expect(a.classe.archivee, isTrue);
    expect(a.nbEleves, 1);
    expect(a.nbMatieres, 2);

    // Le filtre les affiche, marquées « archivée ».
    await tester.tap(chipClasses);
    await tester.pump();
    await attendre(tester, find.text('8e A (archivée)'));
    expect(find.text('8e B'), findsOneWidget);

    // Restauration : la classe revient, plus marquée.
    await actionClasse(tester, 'Restaurer');
    await attendre(tester, find.text('8e A'));
    expect(find.text('8e A (archivée)'), findsNothing);
    final apres = (await tester.runAsync(() => etat.services.classes.obtenir(classeId)))!;
    expect(apres.archivee, isFalse);
    await fin(tester);
  });

  testWidgets(
      'une matière archivée à partir de février : les mois d\'avant ne sont pas proposés, elle se restaure',
      (tester) async {
    await demarrer(tester, prealable: (s, insc) async {
      await s.notes.enregistrer(
        inscriptionId: insc,
        matiereId: mathsId,
        mois: 10,
        saisie: Saisie.valeur(1400),
      );
    });
    await attendre(tester, find.text('Maths'));
    expect(chipMatieres, findsNothing);

    await tester.tap(find.byTooltip('Archiver').first);
    await tester.pump();
    await attendre(tester, find.text('Archiver la matière'));
    expect(choixMois, findsOneWidget);
    // Octobre a une note : « Dès que possible » (null), puis novembre à juin.
    final liste = tester.widget<DropdownButton<int?>>(choixMois);
    expect([for (final i in liste.items!) i.value], [null, 11, 12, 1, 2, 3, 4, 5, 6]);
    expect(find.text('Dès que possible (Novembre)'), findsOneWidget);

    await tester.tap(choixMois);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Février').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(boutonArchiver);
    await tester.pump();
    await attendreAbsent(tester, find.text('Archiver la matière'));

    // Février à juin sont archivés : la matière n'est plus dans la liste de travail.
    await attendreAbsent(tester, find.text('Maths'));
    await attendre(tester, chipMatieres);
    expect(find.text('Matières archivées (1)'), findsOneWidget);
    final m = await maths(tester);
    expect(m.archivee, isTrue);
    expect([for (final mois in [10, 11, 12, 1, 2, 6]) m.archiveeAu(mois)],
        [false, false, false, false, true, true]);
    expect(m.coefficientAu(10), 200, reason: 'le coefficient ne change pas');

    // Le filtre l'affiche, avec son mois d'archivage.
    await tester.tap(chipMatieres);
    await tester.pump();
    await attendre(tester, find.text('Maths'));
    expect(find.textContaining('· archivée à partir de février'), findsOneWidget);

    // Restauration : plus aucun mois archivé.
    await tester.tap(find.byTooltip('Restaurer'));
    await tester.pump();
    await attendreAbsent(tester, find.textContaining('· archivée à partir de février'));
    final restauree = await maths(tester);
    expect(restauree.archivee, isFalse);
    expect([for (final mois in [10, 11, 12, 1, 2, 6]) restauree.archiveeAu(mois)],
        [false, false, false, false, false, false]);
    // La note d'octobre n'a jamais été touchée.
    final notes = (await tester.runAsync(() => gdb.db.query('note')))!;
    expect(notes.single['valeur'], 1400);
    await fin(tester);
  });

  testWidgets('tous les mois verrouillés : la matière ne peut plus être archivée', (tester) async {
    await demarrer(tester, prealable: (s, insc) async {
      for (final mois in moisScolaires) {
        await s.notes.verrouiller(classeId, mois);
      }
    });
    await attendre(tester, find.text('Maths'));
    await tester.tap(find.byTooltip('Archiver').first);
    await tester.pump();
    await attendre(tester, find.text('Archiver la matière'));
    expect(find.byKey(const Key('archivage_aucun_mois')), findsOneWidget);
    expect(choixMois, findsNothing);
    expect(tester.widget<FilledButton>(boutonArchiver).onPressed, isNull);

    await tester.tap(find.text('Annuler'));
    await tester.pump();
    await attendreAbsent(tester, find.text('Archiver la matière'));
    expect((await maths(tester)).archivee, isFalse);
    await fin(tester);
  });
}
