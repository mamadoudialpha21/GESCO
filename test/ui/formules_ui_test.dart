import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gesco/app/etat_app.dart';
import 'package:gesco/app/services.dart';
import 'package:gesco/app/session.dart';
import 'package:gesco/data/gesco_database.dart';
import 'package:gesco/data/modeles_securite.dart';
import 'package:gesco/domain/calendrier.dart';
import 'package:gesco/domain/formules_calcul.dart';
import 'package:gesco/domain/niveaux.dart';
import 'package:gesco/domain/permissions.dart';
import 'package:gesco/ui/parametres/onglet_formules.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Onglet « Formules de calcul » : choix du modèle GESCO ou de formules écrites,
/// validation en direct, test sur des notes fictives, activation, retour au
/// modèle, année archivée, droits.
///
/// Notes fictives proposées par défaut : octobre 12, novembre 13,5, décembre 11,
/// janvier 14, février 12,5, mars 15, avril 13, mai 12, juin 16.
void main() {
  sqfliteFfiInit();

  late GescoDatabase gdb;
  late EtatApp etat;

  FormulesCalcul modele(Calendrier c, String cle) =>
      FormulesCalcul.depuisModele(cle, c.periodesFormules, prefixe: c.prefixePeriode)!;

  /// Prépare une année 2026-2027 active. [preparer] reçoit des services sans
  /// contrôle d'accès et l'identifiant de l'année ; il peut retourner l'année à
  /// afficher (par défaut : l'année active).
  Future<void> demarrer(
    WidgetTester tester, {
    Session? session,
    Size taille = const Size(1500, 7000),
    Future<int?> Function(Services admin, int anneeId)? preparer,
  }) async {
    tester.view.physicalSize = taille;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    gdb = (await tester.runAsync(() => GescoDatabase.ouvrir(
          fabrique: databaseFactoryFfi,
          chemin: inMemoryDatabasePath,
        )))!;
    final admin = Services(gdb, session: Session.sansControle(), iterations: 2);
    int? affichee;
    await tester.runAsync(() async {
      final annee = await admin.annees.creer('2026-2027', activer: true);
      if (preparer != null) affichee = await preparer(admin, annee.id);
    });
    etat = EtatApp(
      Services(gdb, session: session ?? Session.sansControle(), iterations: 2),
      chemin: 'en mémoire',
    );
    await tester.runAsync(() async {
      await etat.charger();
      if (affichee != null) etat.choisirAnnee(affichee!);
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: etat,
            builder: (context, _) => OngletFormules(etat: etat),
          ),
        ),
      ),
    );
  }

  Future<void> attendre(WidgetTester tester, Finder f) async {
    for (var i = 0; i < 60; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 100));
      if (f.evaluate().isNotEmpty) return;
    }
    fail('Élément introuvable : $f');
  }

  /// Attend que le calendrier enregistré (primaire par défaut) vérifie [condition].
  Future<Calendrier> attendreCalendrier(
    WidgetTester tester,
    bool Function(Calendrier) condition, {
    Cycle cycle = Cycle.primaire,
  }) async {
    for (var i = 0; i < 60; i++) {
      final c = (await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        return etat.services.calendriers.lire(etat.anneeId!, cycle: cycle);
      }))!;
      await tester.pump(const Duration(milliseconds: 100));
      if (condition(c)) return c;
    }
    fail('Le calendrier enregistré n\'a pas la valeur attendue.');
  }

  Future<void> fin(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() => gdb.fermer());
  }

  String texte(WidgetTester tester, String cle) =>
      tester.widget<Text>(find.byKey(Key(cle))).data!;

  String valeur(WidgetTester tester, String cle) =>
      tester.widget<TextField>(find.byKey(Key(cle))).controller!.text;

  Future<void> choisirFormules(WidgetTester tester) async {
    await attendre(tester, find.byKey(const Key('methode_formules')));
    await tester.tap(find.byKey(const Key('methode_formules')));
    await tester.pump();
  }

  Future<void> ecrire(WidgetTester tester, String cle, String contenu) async {
    await tester.enterText(find.byKey(Key(cle)), contenu);
    await tester.pump();
  }

  Future<void> choisirCycle(WidgetTester tester, Cycle cycle) async {
    await attendre(tester, find.byKey(Key('cycle_formules_${cycle.cle}')));
    await tester.tap(find.byKey(Key('cycle_formules_${cycle.cle}')));
    await tester.pump();
  }

  bool actif(WidgetTester tester, String cle) =>
      tester.widget<ButtonStyleButton>(find.byKey(Key(cle))).onPressed != null;

  testWidgets('primaire : le modèle GESCO est affiché, sans formules activées', (tester) async {
    await demarrer(tester);
    await attendre(tester, find.byKey(const Key('description_modele_gesco')));
    expect(texte(tester, 'description_modele_gesco'), contains('moyenne des moyennes des compositions'));
    expect(texte(tester, 'description_modele_gesco'),
        contains('n\'est pas présenté comme une règle officielle'));
    expect(
      tester.widget<SegmentedButton<bool>>(find.byType(SegmentedButton<bool>)).selected,
      {false},
    );
    for (final cle in ['formule_t1', 'activer_formules', 'retirer_formules', 'formules_actives_signal']) {
      expect(find.byKey(Key(cle)), findsNothing, reason: cle);
    }
    await fin(tester);
  });

  testWidgets('« Mes formules » propose le modèle équivalent au calcul actuel et le teste',
      (tester) async {
    await demarrer(tester);
    await choisirFormules(tester);

    expect(valeur(tester, 'formule_t1'), 'décembre');
    expect(valeur(tester, 'formule_t2'), 'mars');
    expect(valeur(tester, 'formule_t3'), 'juin');
    expect(valeur(tester, 'formule_annee'), 'moy(C1; C2; C3)');
    // Les compositions n'ont pas de formules A, B, C : seule la moyenne des mois.
    expect(find.byKey(const Key('modele_moyenne_mois')), findsOneWidget);
    expect(find.byKey(const Key('modele_formule_a')), findsNothing);

    expect(texte(tester, 'test_resultat_t1'), 'Compo 1 (décembre) : 11,00');
    expect(texte(tester, 'test_resultat_t2'), 'Compo 2 (mars) : 15,00');
    expect(texte(tester, 'test_resultat_t3'), 'Compo 3 (juin) : 16,00');
    expect(texte(tester, 'test_resultat_annee'), 'Année : 14,00');
    expect(find.byKey(const Key('avertissement_formules_echelle')), findsNothing);
    await fin(tester);
  });

  testWidgets('collège : point de départ = formule A de l\'année ; formule C avertit au-delà de 20',
      (tester) async {
    await demarrer(tester);
    await choisirCycle(tester, Cycle.college);
    await attendre(tester, find.textContaining('année en cours : formule A'));
    await choisirFormules(tester);

    expect(valeur(tester, 'formule_t1'),
        '(2 * janvier + arrondi(moy(octobre; novembre; décembre))) / 3');
    expect(valeur(tester, 'formule_t2'),
        '(2 * juin + arrondi(moy(février; mars; avril; mai))) / 3');
    expect(valeur(tester, 'formule_annee'), '(S1 + S2) / 2');
    // S1 : moy(12 ; 13,5 ; 11) = 12,17 ; (28 + 12,17) / 3 = 13,39
    // S2 : moy(12,5 ; 15 ; 13 ; 12) = 13,125 -> 13,13 ; (32 + 13,13) / 3 = 15,04
    // Année : (13,39 + 15,04) / 2 = 14,215 -> 14,22 (le demi monte)
    expect(texte(tester, 'test_resultat_t1'), 'Semestre 1 : 13,39');
    expect(texte(tester, 'test_resultat_t2'), 'Semestre 2 : 15,04');
    expect(texte(tester, 'test_resultat_annee'), 'Année : 14,22');
    expect(find.byKey(const Key('avertissement_formules_echelle')), findsNothing);

    await tester.tap(find.byKey(const Key('modele_formule_c')));
    await tester.pump();
    expect(valeur(tester, 'formule_t1'), '(2 * janvier + octobre + novembre + décembre) / 3');
    // S1 : (28 + 12 + 13,5 + 11) / 3 = 21,50 ; S2 : (32 + 52,5) / 3 = 28,17 ;
    // année : (21,50 + 28,17) / 2 = 24,835 -> 24,84.
    expect(texte(tester, 'test_resultat_t1'), 'Semestre 1 : 21,50');
    expect(texte(tester, 'test_resultat_t2'), 'Semestre 2 : 28,17');
    expect(texte(tester, 'test_resultat_annee'), 'Année : 24,84');
    expect(find.byKey(const Key('avertissement_formules_echelle')), findsOneWidget);
    expect(texte(tester, 'description_modele'), contains('peut dépasser 20'));
    await fin(tester);
  });

  testWidgets('formule invalide : message en français, activation bloquée, test sans moyenne',
      (tester) async {
    await demarrer(tester);
    await choisirFormules(tester);
    expect(actif(tester, 'activer_formules'), isTrue);
    expect(find.byKey(const Key('formules_activation_bloquee')), findsNothing);

    await ecrire(tester, 'formule_t1', '(2 *');
    expect(find.byKey(const Key('erreur_formule_t1_0')), findsOneWidget);
    expect(texte(tester, 'erreur_formule_t1_0'),
        startsWith('Formule de « Compo 1 (décembre) » : '));
    expect(actif(tester, 'activer_formules'), isFalse);
    expect(find.byKey(const Key('formules_activation_bloquee')), findsOneWidget);
    expect(texte(tester, 'test_resultat_t1'), 'Compo 1 (décembre) : pas de moyenne');
    // Les autres périodes se calculent toujours ; la moyenne de l'année ignore
    // la période sans résultat : (15 + 16) / 2 = 15,50.
    expect(texte(tester, 'test_resultat_annee'), 'Année : 15,50');

    // Un mois qui n'est pas dans la période.
    await ecrire(tester, 'formule_t1', 'juin');
    expect(texte(tester, 'erreur_formule_t1_0'), contains('« juin » n\'appartient pas à cette période'));
    expect(actif(tester, 'activer_formules'), isFalse);

    // Un nom inconnu.
    await ecrire(tester, 'formule_t1', 'décembr');
    // Les noms sont comparés sans accent ni majuscule : le message les rappelle ainsi.
    expect(texte(tester, 'erreur_formule_t1_0'), contains('« decembr » n\'est pas un mois'));

    // Formule de l'année avec une période qui n'existe pas.
    await ecrire(tester, 'formule_t1', 'décembre');
    expect(find.byKey(const Key('erreur_formule_t1_0')), findsNothing);
    await ecrire(tester, 'formule_annee', '(C1 + C4) / 2');
    expect(texte(tester, 'erreur_formule_annee_0'), contains('n\'est pas une période de ce cycle'));
    expect(actif(tester, 'activer_formules'), isFalse);

    // Correction : tout redevient actif.
    await ecrire(tester, 'formule_annee', 'moy(C1; C2; C3)');
    expect(find.byKey(const Key('erreur_formule_annee_0')), findsNothing);
    expect(find.byKey(const Key('formules_activation_bloquee')), findsNothing);
    expect(actif(tester, 'activer_formules'), isTrue);
    await fin(tester);
  });

  testWidgets('une formule invalide n\'est jamais enregistrée', (tester) async {
    await demarrer(tester);
    await choisirFormules(tester);
    await ecrire(tester, 'formule_t2', 'mars +');
    await tester.tap(find.byKey(const Key('activer_formules')), warnIfMissed: false);
    await tester.pump();
    expect(find.text('Activer ces formules ?'), findsNothing);
    final c = (await tester.runAsync(
        () => etat.services.calendriers.lire(etat.anneeId!, cycle: Cycle.primaire)))!;
    expect(c.formules, isNull);
    await fin(tester);
  });

  testWidgets('le test utilise des notes fictives modifiables et n\'enregistre rien',
      (tester) async {
    await demarrer(tester);
    await choisirFormules(tester);

    await ecrire(tester, 'test_mois_12', '8');
    expect(texte(tester, 'test_resultat_t1'), 'Compo 1 (décembre) : 8,00');
    // (8 + 15 + 16) / 3 = 13,00
    expect(texte(tester, 'test_resultat_annee'), 'Année : 13,00');

    // Une case vide = pas de note : jamais zéro.
    await ecrire(tester, 'test_mois_3', '');
    expect(texte(tester, 'test_resultat_t2'), 'Compo 2 (mars) : pas de moyenne');
    // (8 + 16) / 2 = 12,00
    expect(texte(tester, 'test_resultat_annee'), 'Année : 12,00');

    // Une virgule décimale est comprise.
    await ecrire(tester, 'test_mois_6', '17,5');
    expect(texte(tester, 'test_resultat_t3'), 'Compo 3 (juin) : 17,50');

    final c = (await tester.runAsync(
        () => etat.services.calendriers.lire(etat.anneeId!, cycle: Cycle.primaire)))!;
    expect(c.formules, isNull, reason: 'le test ne modifie rien');
    await fin(tester);
  });

  testWidgets('activer des formules : confirmation, enregistrement, puis bouton de retour',
      (tester) async {
    await demarrer(tester);
    await choisirFormules(tester);
    // Dernière composition comptée double : (11 + 15 + 2 x 16) / 4 = 14,50.
    await ecrire(tester, 'formule_annee', '(C1 + C2 + 2 * C3) / 4');
    expect(texte(tester, 'test_resultat_annee'), 'Année : 14,50');

    await tester.tap(find.byKey(const Key('activer_formules')));
    await tester.pumpAndSettle();
    expect(find.text('Activer ces formules ?'), findsOneWidget);
    // Annuler ne change rien.
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    final avant = (await tester.runAsync(
        () => etat.services.calendriers.lire(etat.anneeId!, cycle: Cycle.primaire)))!;
    expect(avant.formules, isNull);

    await tester.tap(find.byKey(const Key('activer_formules')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Activer les formules'));
    await tester.pump();
    final c = await attendreCalendrier(tester, (c) => c.formules != null);
    expect(c.type, TypePeriodes.compositions);
    expect(c.formules!.annee, '(C1 + C2 + 2 * C3) / 4');
    expect(c.formules!.periodes, {'t1': 'décembre', 't2': 'mars', 't3': 'juin'});
    expect(c.formules!.modele, 'Moyenne des mois');
    expect(c.erreurs(), isEmpty);

    // L'écran repart de ce qui est enregistré : le bouton de retour apparaît.
    await attendre(tester, find.byKey(const Key('retirer_formules')));
    expect(find.textContaining('Formules activées (Primaire)'), findsOneWidget);
    expect(valeur(tester, 'formule_annee'), '(C1 + C2 + 2 * C3) / 4');
    expect(
      tester.widget<SegmentedButton<bool>>(find.byType(SegmentedButton<bool>)).selected,
      {true},
    );
    await fin(tester);
  });

  testWidgets('les formules d\'un cycle ne changent pas celles d\'un autre', (tester) async {
    await demarrer(tester);
    await choisirFormules(tester);
    await ecrire(tester, 'formule_annee', '(C1 + C2 + 2 * C3) / 4');
    await tester.tap(find.byKey(const Key('activer_formules')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Activer les formules'));
    await tester.pump();
    await attendreCalendrier(tester, (c) => c.formules != null);
    await attendre(tester, find.byKey(const Key('retirer_formules')));

    final college = (await tester.runAsync(
        () => etat.services.calendriers.lire(etat.anneeId!, cycle: Cycle.college)))!;
    expect(college.formules, isNull);
    await choisirCycle(tester, Cycle.college);
    await attendre(tester, find.textContaining('année en cours : formule A'));
    expect(find.byKey(const Key('retirer_formules')), findsNothing);
    await fin(tester);
  });

  testWidgets('revenir au modèle GESCO retire les formules après confirmation', (tester) async {
    await demarrer(
      tester,
      preparer: (admin, id) async {
        final c = Calendrier.compositions;
        await admin.calendriers.enregistrer(
          id,
          c.copyWith(formules: modele(c, 'moyenne_mois')),
          cycle: Cycle.primaire,
        );
        return null;
      },
    );
    await attendre(tester, find.byKey(const Key('retirer_formules')));
    expect(
      tester.widget<SegmentedButton<bool>>(find.byType(SegmentedButton<bool>)).selected,
      {true},
    );

    await tester.tap(find.byKey(const Key('retirer_formules')));
    await tester.pumpAndSettle();
    expect(find.text('Revenir au modèle GESCO ?'), findsOneWidget);
    await tester.tap(find.text('Revenir au modèle'));
    await tester.pump();
    final c = await attendreCalendrier(tester, (c) => c.formules == null);
    expect(c, Calendrier.compositions);

    await attendre(tester, find.byKey(const Key('description_modele_gesco')));
    expect(find.byKey(const Key('retirer_formules')), findsNothing);
    expect(find.textContaining('Modèle GESCO rétabli (Primaire)'), findsOneWidget);
    await fin(tester);
  });

  testWidgets('choisir le modèle GESCO alors que des formules sont enregistrées le signale',
      (tester) async {
    await demarrer(
      tester,
      preparer: (admin, id) async {
        final c = Calendrier.compositions;
        await admin.calendriers.enregistrer(
          id,
          c.copyWith(formules: modele(c, 'moyenne_mois')),
          cycle: Cycle.primaire,
        );
        return null;
      },
    );
    await attendre(tester, find.byKey(const Key('methode_gesco')));
    await tester.tap(find.byKey(const Key('methode_gesco')));
    await tester.pump();
    expect(find.byKey(const Key('formules_actives_signal')), findsOneWidget);
    expect(find.byKey(const Key('retirer_formules')), findsOneWidget);
    expect(find.byKey(const Key('formule_t1')), findsNothing);
    // Rien n'est retiré tant que le retrait n'est pas confirmé.
    final c = (await tester.runAsync(
        () => etat.services.calendriers.lire(etat.anneeId!, cycle: Cycle.primaire)))!;
    expect(c.formules, isNotNull);
    await fin(tester);
  });

  testWidgets('année archivée : formules visibles mais verrouillées', (tester) async {
    await demarrer(
      tester,
      preparer: (admin, id) async {
        final c = Calendrier.compositions;
        await admin.calendriers.enregistrer(
          id,
          c.copyWith(formules: modele(c, 'moyenne_mois')),
          cycle: Cycle.primaire,
        );
        // L'année active ne peut pas être archivée : la suivante prend sa place.
        await admin.annees.creer('2027-2028', activer: true);
        await admin.annees.archiver(id);
        return id;
      },
    );
    await attendre(tester, find.byKey(const Key('formule_t1')));
    expect(etat.anneeCourante!.archivee, isTrue);
    expect(find.byKey(const Key('formules_annee_archivee')), findsOneWidget);
    expect(find.textContaining('ses formules de calcul ne peuvent plus être modifiées'),
        findsWidgets);
    expect(tester.widget<TextField>(find.byKey(const Key('formule_t1'))).enabled, isFalse);
    expect(tester.widget<TextField>(find.byKey(const Key('formule_annee'))).enabled, isFalse);
    expect(tester.widget<ActionChip>(find.byKey(const Key('modele_moyenne_mois'))).onPressed,
        isNull);
    expect(
      tester.widget<SegmentedButton<bool>>(find.byType(SegmentedButton<bool>)).onSelectionChanged,
      isNull,
    );
    for (final cle in ['activer_formules', 'retirer_formules', 'ins_moy(']) {
      expect(find.byKey(Key(cle)), findsNothing, reason: cle);
    }
    // Le test sur notes fictives reste disponible.
    expect(texte(tester, 'test_resultat_annee'), 'Année : 14,00');
    await fin(tester);
  });

  testWidgets('sans l\'autorisation de gérer les paramètres : lecture seule', (tester) async {
    final session = Session()
      ..ouvrir(const Utilisateur(
        id: 1,
        identifiant: 'lecteur',
        nomComplet: 'Lecteur',
        role: RoleUtilisateur.consultation,
        actif: true,
        creeLe: '2026-01-01',
        permissionsPersonnalisees: {
          Permission.tableauDeBord,
          Permission.etablissementVoir,
          Permission.anneesVoir,
          Permission.classesVoir,
          Permission.elevesVoir,
          Permission.notesVoir,
          Permission.resultatsVoir,
        },
      ));
    await demarrer(
      tester,
      session: session,
      preparer: (admin, id) async {
        final c = Calendrier.compositions;
        await admin.calendriers.enregistrer(
          id,
          c.copyWith(formules: modele(c, 'moyenne_mois')),
          cycle: Cycle.primaire,
        );
        return null;
      },
    );
    await attendre(tester, find.byKey(const Key('formule_t1')));
    expect(find.byKey(const Key('formules_lecture_seule')), findsOneWidget);
    expect(tester.widget<TextField>(find.byKey(const Key('formule_t1'))).enabled, isFalse);
    for (final cle in ['activer_formules', 'retirer_formules']) {
      expect(find.byKey(Key(cle)), findsNothing, reason: cle);
    }
    await fin(tester);
  });

  testWidgets('les boutons d\'aide insèrent le texte dans le dernier champ touché', (tester) async {
    await demarrer(tester);
    await choisirFormules(tester);
    await ecrire(tester, 'formule_annee', '');
    await tester.tap(find.byKey(const Key('ins_moy(')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('ins_C1')));
    await tester.pump();
    expect(valeur(tester, 'formule_annee'), 'moy(C1');
    await fin(tester);
  });

  for (final (nom, cycle) in [('primaire', Cycle.primaire), ('collège', Cycle.college)]) {
    testWidgets('téléphone 360 px, $nom : aucun débordement', (tester) async {
      await demarrer(tester, taille: const Size(360, 9000));
      await attendre(tester, find.byKey(const Key('methode_gesco')));
      expect(tester.takeException(), isNull);
      if (cycle != Cycle.primaire) {
        await choisirCycle(tester, cycle);
        await attendre(tester, find.textContaining('année en cours : formule A'));
      }
      expect(tester.takeException(), isNull);
      await choisirFormules(tester);
      expect(tester.takeException(), isNull);
      // Des erreurs longues ne doivent pas déborder non plus.
      await ecrire(tester, 'formule_annee', '(S1 + S9 +');
      expect(tester.takeException(), isNull);
      await fin(tester);
    });
  }
}
