import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gesco/app/etat_app.dart';
import 'package:gesco/app/services.dart';
import 'package:gesco/app/session.dart';
import 'package:gesco/data/gesco_database.dart';
import 'package:gesco/data/modeles_donnees.dart';
import 'package:gesco/ui/parametres/onglet_etablissement.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  late GescoDatabase gdb;
  late EtatApp etat;

  Future<void> demarrer(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 3200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    gdb = (await tester.runAsync(() => GescoDatabase.ouvrir(
          fabrique: databaseFactoryFfi,
          chemin: inMemoryDatabasePath,
        )))!;
    etat = EtatApp(
      Services(gdb, session: Session.sansControle(), iterations: 2),
      chemin: 'en mémoire',
    );
    await tester.runAsync(() async {
      await etat.services.etablissements
          .enregistrer(const Etablissement(nom: 'Groupe Scolaire Nialy', devise: 'Travail'));
      await etat.charger();
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: etat,
            builder: (context, _) => OngletEtablissement(etat: etat),
          ),
        ),
      ),
    );
  }

  Future<Etablissement> lire(WidgetTester tester) async =>
      (await tester.runAsync(() => etat.services.etablissements.lire()))!;

  /// Attend (jusqu'à 6 s) que la fiche enregistrée vérifie [condition].
  Future<Etablissement> attendreFiche(
    WidgetTester tester,
    bool Function(Etablissement) condition,
  ) async {
    for (var i = 0; i < 60; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 100));
      final e = await lire(tester);
      if (condition(e)) return e;
    }
    fail('La fiche de l\'établissement n\'a pas été enregistrée.');
  }

  String texteChamp(WidgetTester tester, String cle) =>
      tester.widget<TextField>(find.byKey(Key(cle))).controller!.text;

  Future<void> enregistrer(WidgetTester tester) async {
    final bouton = find.text('Enregistrer');
    await tester.ensureVisible(bouton);
    await tester.tap(bouton);
    await tester.pump();
  }

  testWidgets('les champs du bulletin « Modèle Guinée » existent, avec les valeurs par défaut',
      (tester) async {
    await demarrer(tester);
    for (final cle in [
      'etab_ministere',
      'etab_ire',
      'etab_dep_dce',
      'etab_ville',
      'etab_titre_signataire',
      'etab_couleur',
    ]) {
      expect(find.byKey(Key(cle)), findsOneWidget, reason: cle);
    }
    expect(texteChamp(tester, 'etab_ministere'), '');
    expect(texteChamp(tester, 'etab_titre_signataire'), 'Le Directeur Général');
    expect(texteChamp(tester, 'etab_couleur'), '#C2258F');
    expect(find.text('Bulletin « Modèle Guinée »'), findsOneWidget);
    expect(find.textContaining('drapeau de la Guinée est utilisé'), findsOneWidget);
    await tester.runAsync(() => gdb.fermer());
  });

  testWidgets('saisie, enregistrement et relecture de tous les champs', (tester) async {
    await demarrer(tester);
    await tester.enterText(find.byKey(const Key('etab_ministere')), 'MEPU-A');
    await tester.enterText(find.byKey(const Key('etab_ire')), 'CONAKRY');
    await tester.enterText(find.byKey(const Key('etab_dep_dce')), 'TOMBOLIA');
    await tester.enterText(find.byKey(const Key('etab_ville')), 'Conakry');
    await tester.enterText(find.byKey(const Key('etab_titre_signataire')), 'Le Proviseur');
    await tester.enterText(find.byKey(const Key('etab_couleur')), '#1f3a68');
    await enregistrer(tester);

    final e = await attendreFiche(tester, (e) => e.ministere == 'MEPU-A');
    expect(e.ire, 'CONAKRY');
    expect(e.depDce, 'TOMBOLIA');
    expect(e.ville, 'Conakry');
    expect(e.titreSignataire, 'Le Proviseur');
    expect(e.couleurTableau, '#1F3A68');
    // Les champs d'avant sont conservés.
    expect(e.nom, 'Groupe Scolaire Nialy');
    expect(e.devise, 'Travail');
    expect(e.drapeau, isNull);
    await tester.runAsync(() => gdb.fermer());
  });

  testWidgets('une couleur proposée remplit le champ et l\'aperçu', (tester) async {
    await demarrer(tester);
    await tester.ensureVisible(find.byKey(const Key('etab_couleur_#1F3A68')));
    await tester.tap(find.byKey(const Key('etab_couleur_#1F3A68')));
    await tester.pump();
    expect(texteChamp(tester, 'etab_couleur'), '#1F3A68');
    final apercu = tester.widget<Container>(find.byKey(const Key('etab_couleur_apercu')));
    expect((apercu.decoration! as BoxDecoration).color, const Color(0xFF1F3A68));
    await tester.runAsync(() => gdb.fermer());
  });

  testWidgets('couleur non valide : signalée, refusée, rien n\'est enregistré', (tester) async {
    await demarrer(tester);
    await tester.enterText(find.byKey(const Key('etab_ministere')), 'MEPU-A');
    await tester.enterText(find.byKey(const Key('etab_couleur')), 'rouge');
    await tester.pump();
    expect(find.text('Couleur non valide'), findsOneWidget);
    await enregistrer(tester);
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.textContaining('La couleur du tableau doit s\'écrire'), findsWidgets);
    final e = await lire(tester);
    expect(e.ministere, '');
    expect(e.couleurTableau, '#C2258F');
    await tester.runAsync(() => gdb.fermer());
  });
}
