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

/// Fenêtre « Modifier la matière » d'une classe : à partir de quel mois un
/// nouveau coefficient s'applique.
///
/// Classe de collège « 8e A » : Maths (coefficient 2) et Français (coefficient 2).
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
      final classe = await services.classes.creer(anneeId: annee, nom: '8e A', niveauCode: 8);
      classeId = classe.id;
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

  final choixMois = find.byKey(const Key('coefficient_a_partir_du_mois'));
  final fenetre = find.text('Modifier la matière');
  Finder champCoefficient() => find.widgetWithText(TextField, 'Coefficient');

  /// Ouvre la fenêtre de la première matière (Maths).
  Future<void> ouvrirMaths(WidgetTester tester) async {
    await attendre(tester, find.text('Maths'));
    await tester.tap(find.byTooltip('Modifier').first);
    await tester.pump();
    await attendre(tester, fenetre);
  }

  Future<MatiereClasse> maths(WidgetTester tester) async => (await tester.runAsync(
          () async => (await etat.services.matieres.lister(classeId)).firstWhere(
                (m) => m.id == mathsId,
              )))!;

  testWidgets(
      'octobre et novembre déjà notés : ils ne sont pas proposés, le changement commence au mois choisi',
      (tester) async {
    await demarrer(tester, prealable: (s, insc) async {
      for (final mois in [10, 11]) {
        await s.notes.enregistrer(
          inscriptionId: insc,
          matiereId: mathsId,
          mois: mois,
          saisie: Saisie.valeur(1400),
        );
      }
    });
    await ouvrirMaths(tester);

    // Rien n'est modifié : pas de choix de mois.
    expect(choixMois, findsNothing);

    // Le coefficient passe de 2 à 4 : le choix du mois apparaît.
    await tester.enterText(champCoefficient(), '4');
    await tester.pump();
    expect(choixMois, findsOneWidget);
    final liste = tester.widget<DropdownButton<int?>>(choixMois);
    // « Dès que possible » (null), puis décembre à juin : octobre et novembre ont des notes.
    expect([for (final i in liste.items!) i.value], [null, 12, 1, 2, 3, 4, 5, 6]);
    expect(find.text('Dès que possible (Décembre)'), findsOneWidget);

    await tester.tap(choixMois);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Février').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Enregistrer'));
    await tester.pump();
    await attendreAbsent(tester, fenetre);

    // Février : octobre à janvier gardent le coefficient 2, février à juin ont le 4.
    final m = await maths(tester);
    expect(m.coefficient, 400);
    expect(m.coefficientAu(10), 200);
    expect(m.coefficientAu(11), 200);
    expect(m.coefficientAu(12), 200);
    expect(m.coefficientAu(1), 200);
    expect(m.coefficientAu(2), 400);
    expect(m.coefficientAu(6), 400);
    await attendre(
      tester,
      find.textContaining('Coefficient 4 après janvier (2 jusqu\'en janvier)'),
    );
    await attendre(tester, find.textContaining('à partir de février'));
    await fin(tester);
  });

  testWidgets('sans choisir de mois, le changement commence au premier mois libre', (tester) async {
    await demarrer(tester, prealable: (s, insc) async {
      await s.notes.enregistrer(
        inscriptionId: insc,
        matiereId: mathsId,
        mois: 10,
        saisie: Saisie.valeur(1400),
      );
    });
    await ouvrirMaths(tester);
    await tester.enterText(champCoefficient(), '3');
    await tester.pump();
    await tester.tap(find.text('Enregistrer'));
    await tester.pump();
    await attendreAbsent(tester, fenetre);

    // Octobre est noté : le coefficient 3 commence en novembre.
    final m = await maths(tester);
    expect(m.coefficient, 300);
    expect(m.coefficientAu(10), 200);
    expect(m.coefficientAu(11), 300);
    await attendre(tester, find.textContaining('à partir de novembre'));
    await fin(tester);
  });

  testWidgets('tous les mois verrouillés : le coefficient ne peut plus changer, le nom si',
      (tester) async {
    await demarrer(tester, prealable: (s, insc) async {
      for (final mois in moisScolaires) {
        await s.notes.verrouiller(classeId, mois);
      }
    });
    await ouvrirMaths(tester);

    await tester.enterText(champCoefficient(), '3');
    await tester.pump();
    expect(find.byKey(const Key('coefficient_aucun_mois')), findsOneWidget);
    expect(choixMois, findsNothing);

    // L'enregistrement est refusé : la fenêtre reste ouverte.
    await tester.tap(find.text('Enregistrer'));
    await tester.pump();
    expect(fenetre, findsOneWidget);
    expect(find.text('Tous les mois ont déjà des notes ou sont verrouillés.'), findsOneWidget);
    expect((await maths(tester)).coefficient, 200);

    // Le coefficient reprend sa valeur : le message disparaît et le nom se change.
    await tester.enterText(champCoefficient(), '2');
    await tester.pump();
    expect(find.byKey(const Key('coefficient_aucun_mois')), findsNothing);
    await tester.enterText(find.widgetWithText(TextField, 'Nom de la matière'), 'Mathématiques');
    await tester.tap(find.text('Enregistrer'));
    await tester.pump();
    await attendreAbsent(tester, fenetre);
    final m = await maths(tester);
    expect(m.nom, 'Mathématiques');
    expect(m.coefficient, 200);
    expect(m.coefficientAChange, isFalse);
    await fin(tester);
  });
}
