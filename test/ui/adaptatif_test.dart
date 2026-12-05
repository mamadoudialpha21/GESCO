import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart' hide Evaluation;
import 'package:gesco/app/etat_app.dart';
import 'package:gesco/app/services.dart';
import 'package:gesco/app/session.dart';
import 'package:gesco/data/gesco_database.dart';
import 'package:gesco/data/modeles_donnees.dart';
import 'package:gesco/domain/modeles.dart';
import 'package:gesco/ui/commun/taille_ecran.dart';
import 'package:gesco/ui/coquille.dart';
import 'package:gesco/ui/theme.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Pages de l'application : clé du menu et titre affiché dans la barre du haut.
const pages = <(String, String)>[
  ('tableau_de_bord', 'Tableau de bord'),
  ('inscriptions', 'Inscriptions'),
  ('notes', 'Notes'),
  ('resultats', 'Résultats'),
  ('excel', 'Fichiers Excel'),
  ('parametres', 'Paramètres'),
  ('securite', 'Sécurité'),
];

/// Tailles d'écran : téléphone, tablette en portrait, petit ordinateur.
const tailles = <(String, Size)>[
  ('téléphone 360×780', Size(360, 780)),
  ('tablette 768×1024', Size(768, 1024)),
  ('ordinateur 1024×700', Size(1024, 700)),
];

void main() {
  sqfliteFfiInit();

  late GescoDatabase gdb;
  late EtatApp etat;

  /// Laisse la base répondre (temps réel) puis dessine les écrans obtenus.
  Future<void> laisserCharger(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
      await tester.pump(const Duration(milliseconds: 80));
    }
  }

  Future<void> demarrer(WidgetTester tester, Size taille) async {
    tester.view.physicalSize = taille;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    gdb = (await tester.runAsync(() => GescoDatabase.ouvrir(
          fabrique: databaseFactoryFfi,
          chemin: inMemoryDatabasePath,
        )))!;
    etat = EtatApp(Services(gdb, session: Session(), iterations: 2), chemin: 'en mémoire');
    await tester.runAsync(() async {
      final s = etat.services;
      // Sans compte d'abord : sans quoi les écritures de départ sont refusées.
      await etat.acces.charger();
      await etat.acces.utiliserSansCompte();
      await s.etablissements.enregistrer(const Etablissement(nom: 'Groupe Scolaire Test'));
      final annee = await s.annees.creer('2026-2027', activer: true);
      final a = await s.classes.creer(anneeId: annee.id, nom: '10e A', niveau: '10e année');
      final maths = (await s.matieres.ajouter(classeId: a.id, nom: 'Mathématiques', coefficient: 400)).id;
      final fr = (await s.matieres.ajouter(classeId: a.id, nom: 'Français', coefficient: 300)).id;
      final ids = <int>[];
      for (final (i, nom) in ['BARRY Mamadou', 'DIALLO Aminata', 'CAMARA Fatou'].indexed) {
        final morceaux = nom.split(' ');
        ids.add(await s.eleves.inscrire(
          Eleve(
            matricule: '2026-000${i + 1}',
            nom: morceaux[0],
            prenom: morceaux[1],
            sexe: i == 0 ? 'M' : 'F',
          ),
          anneeId: annee.id,
          classeId: a.id,
        ));
      }
      for (final (i, id) in ids.indexed) {
        await s.notes.enregistrer(
          inscriptionId: id,
          matiereId: maths,
          mois: 11,
          saisie: Saisie.valeur(1200 + 300 * i),
        );
        await s.notes.enregistrer(
          inscriptionId: id,
          matiereId: fr,
          mois: 11,
          saisie: Saisie.valeur(1500 - 200 * i),
        );
      }
      await etat.charger();
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: construireTheme(),
        locale: const Locale('fr'),
        supportedLocales: const [Locale('fr')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Coquille(etat: etat),
      ),
    );
    await laisserCharger(tester);
  }

  Future<void> fin(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() => gdb.fermer());
  }

  /// Va à une page par le menu de la taille d'écran courante (sur téléphone,
  /// les dernières pages sont derrière « Plus »).
  Future<void> aller(WidgetTester tester, String cle) async {
    if (find.byKey(Key('menu_$cle')).evaluate().isEmpty) {
      await tester.tap(find.byKey(const Key('menu_plus')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }
    await tester.tap(find.byKey(Key('menu_$cle')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await laisserCharger(tester);
  }

  group('catégories de taille d\'écran', () {
    test('les seuils : 600 px et 1024 px', () {
      expect(TailleEcran.pour(320), TailleEcran.telephone);
      expect(TailleEcran.pour(599.9), TailleEcran.telephone);
      expect(TailleEcran.pour(600), TailleEcran.tablette);
      expect(TailleEcran.pour(820), TailleEcran.tablette);
      expect(TailleEcran.pour(1023.9), TailleEcran.tablette);
      expect(TailleEcran.pour(1024), TailleEcran.ordinateur);
      expect(TailleEcran.pour(1920), TailleEcran.ordinateur);
    });
  });

  group('navigation', () {
    testWidgets('téléphone : barre du bas avec quatre pages et « Plus »', (tester) async {
      await demarrer(tester, const Size(360, 780));
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byKey(const Key('menu_compact')), findsNothing);
      for (final cle in ['tableau_de_bord', 'inscriptions', 'notes', 'resultats', 'plus']) {
        expect(find.byKey(Key('menu_$cle')), findsOneWidget, reason: cle);
      }
      // Les autres pages ne sont pas dans la barre mais derrière « Plus ».
      for (final cle in ['excel', 'parametres', 'securite']) {
        expect(find.byKey(Key('menu_$cle')), findsNothing, reason: cle);
      }
      await tester.tap(find.byKey(const Key('menu_plus')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      for (final cle in ['excel', 'parametres', 'securite']) {
        expect(find.byKey(Key('menu_$cle')), findsOneWidget, reason: cle);
      }
      await fin(tester);
    });

    testWidgets('téléphone : une page de « Plus » s\'ouvre et « Plus » reste sélectionné',
        (tester) async {
      await demarrer(tester, const Size(360, 780));
      await aller(tester, 'excel');
      expect(find.text('Fichiers Excel'), findsWidgets);
      final barre = tester.widget<NavigationBar>(find.byType(NavigationBar));
      expect(barre.selectedIndex, 4);
      await aller(tester, 'notes');
      expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 2);
      await fin(tester);
    });

    testWidgets('tablette : menu réduit sur le côté, sans barre du bas', (tester) async {
      await demarrer(tester, const Size(768, 1024));
      expect(find.byKey(const Key('menu_compact')), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(tester.getSize(find.byKey(const Key('menu_compact'))).width, lessThan(120));
      for (final (cle, _) in pages) {
        expect(find.byKey(Key('menu_$cle')), findsOneWidget, reason: cle);
      }
      await aller(tester, 'parametres');
      expect(find.text('Paramètres'), findsWidgets);
      await fin(tester);
    });

    testWidgets('ordinateur : menu latéral complet', (tester) async {
      await demarrer(tester, const Size(1280, 800));
      expect(find.byKey(const Key('menu_compact')), findsNothing);
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.text('Gestion des notes'), findsOneWidget);
      for (final (cle, titre) in pages) {
        expect(find.byKey(Key('menu_$cle')), findsOneWidget, reason: cle);
        expect(find.descendant(of: find.byKey(Key('menu_$cle')), matching: find.text(titre)),
            findsOneWidget);
      }
      await fin(tester);
    });

    testWidgets('la disposition suit la largeur de la fenêtre quand on la redimensionne',
        (tester) async {
      await demarrer(tester, const Size(1280, 800));
      expect(find.byType(NavigationBar), findsNothing);
      tester.view.physicalSize = const Size(400, 800);
      await tester.pump();
      expect(find.byType(NavigationBar), findsOneWidget);
      tester.view.physicalSize = const Size(800, 800);
      await tester.pump();
      expect(find.byKey(const Key('menu_compact')), findsOneWidget);
      await fin(tester);
    });
  });

  group('téléphone : clavier affiché', () {
    testWidgets('la page Notes laisse la place au tableau et garde la case ouverte',
        (tester) async {
      await demarrer(tester, const Size(360, 780));
      await aller(tester, 'notes');
      expect(find.byKey(const Key('choix_classe')), findsOneWidget);
      expect(find.byKey(const Key('vue_saisie')), findsOneWidget);
      expect(find.byKey(const Key('avancement')), findsOneWidget);
      await tester.tap(find.byKey(const Key('case_0_0')));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const Key('champ_note')), findsOneWidget);

      // Le clavier s'ouvre : en-têtes et résumé disparaissent, l'état de
      // l'enregistrement reste, la case en cours de saisie n'est pas perdue.
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.resetViewInsets);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byKey(const Key('choix_classe')), findsNothing);
      expect(find.byKey(const Key('vue_saisie')), findsNothing);
      expect(find.byKey(const Key('avancement')), findsNothing);
      expect(find.byKey(const Key('statut_enregistrement')), findsOneWidget);
      expect(find.byKey(const Key('champ_note')), findsOneWidget);
      // La case ouverte est le champ de saisie ; les autres cases sont toujours là.
      expect(find.byKey(const Key('case_1_0')), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Le clavier se ferme : tout revient, la case est toujours ouverte.
      tester.view.resetViewInsets();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byKey(const Key('choix_classe')), findsOneWidget);
      expect(find.byKey(const Key('vue_saisie')), findsOneWidget);
      expect(find.byKey(const Key('avancement')), findsOneWidget);
      expect(find.byKey(const Key('champ_note')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await fin(tester);
    });

    testWidgets('sur ordinateur (aucun clavier à l\'écran) rien ne change', (tester) async {
      await demarrer(tester, const Size(1280, 800));
      await aller(tester, 'notes');
      expect(find.byKey(const Key('choix_classe')), findsOneWidget);
      expect(find.byKey(const Key('vue_saisie')), findsOneWidget);
      expect(find.byKey(const Key('avancement')), findsOneWidget);
      await fin(tester);
    });
  });

  // Chaque page est dessinée à chaque taille : un débordement ou une erreur de
  // mise en page fait échouer le test (Flutter les signale comme exceptions).
  for (final (nomTaille, taille) in tailles) {
    group('sans débordement · $nomTaille', () {
      for (final (cle, titre) in pages) {
        testWidgets(titre, (tester) async {
          await demarrer(tester, taille);
          await aller(tester, cle);
          expect(find.text(titre), findsWidgets);
          expect(tester.takeException(), isNull);
          await fin(tester);
        });
      }
    });
  }
}
