import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart' hide Evaluation;
import 'package:gesco/app/etat_app.dart';
import 'package:gesco/app/services.dart';
import 'package:gesco/app/session.dart';
import 'package:gesco/data/gesco_database.dart';
import 'package:gesco/data/modeles_donnees.dart';
import 'package:gesco/domain/modeles.dart';
import 'package:gesco/ui/parametres/onglet_resultats.dart';
import 'package:gesco/ui/resultats/page_resultats.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Formule du semestre : écran de réglage (Paramètres > Résultats) et page
/// Résultats. Valeurs calculées à la main :
///
/// Classe 8e A, Maths seule. FORT : octobre 14,00 ; novembre 15,33 ; décembre
/// 16,00 ; janvier (compo 1) 18,00. FAIBLE : 10,00 chaque mois.
///   Semestre 1 : FORT A 17,04 / B 16,27 / C 27,11 ; FAIBLE A 10,00 / B 10,00 / C 16,67.
///   Novembre (toutes formules) : FORT 15,33 ; FAIBLE 10,00 ; classe (15,33 + 10,00) / 2 = 12,67.
void main() {
  sqfliteFfiInit();

  late GescoDatabase gdb;
  late EtatApp etat;
  late int fort;
  late int faible;
  late int anneeId;
  late int classeId;

  Future<void> attendre(WidgetTester tester, Finder f) async {
    for (var i = 0; i < 80; i++) {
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

  Future<void> ouvrirBase(WidgetTester tester) async {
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
  }

  group('page Résultats', () {
    Future<void> demarrer(WidgetTester tester, FormuleSemestre formule) async {
      await ouvrirBase(tester);
      await tester.runAsync(() async {
        final s = etat.services;
        anneeId = (await s.annees.creer('2026-2027', activer: true)).id;
        await s.configs.enregistrer(
          anneeId,
          ConfigResultats.defaut.avecRegles(formuleSemestre: formule),
        );
        final c = await s.classes.creer(anneeId: anneeId, nom: '8e A', niveauCode: 8);
        classeId = c.id;
        final maths = (await s.matieres.ajouter(classeId: c.id, nom: 'Maths', coefficient: 100)).id;
        fort = await s.eleves.inscrire(
          Eleve(matricule: '2026-0001', nom: 'BARRY', prenom: 'Oumou', sexe: 'F'),
          anneeId: anneeId,
          classeId: c.id,
        );
        faible = await s.eleves.inscrire(
          Eleve(matricule: '2026-0002', nom: 'DIALLO', prenom: 'Mamadou', sexe: 'M'),
          anneeId: anneeId,
          classeId: c.id,
        );
        for (final (mois, v) in [(10, 1400), (11, 1533), (12, 1600), (1, 1800)]) {
          await s.notes.enregistrer(
            inscriptionId: fort,
            matiereId: maths,
            mois: mois,
            saisie: Saisie.valeur(v),
          );
        }
        for (final mois in [10, 11, 12, 1]) {
          await s.notes.enregistrer(
            inscriptionId: faible,
            matiereId: maths,
            mois: mois,
            saisie: const Saisie.valeur(1000),
          );
        }
        await etat.charger();
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListenableBuilder(
              listenable: etat,
              builder: (context, _) => PageResultats(
                etat: etat,
                allerAuxParametres: () {},
                // En janvier : le semestre 1 est la période proposée au collège.
                maintenant: () => DateTime(2027, 1, 15),
              ),
            ),
          ),
        ),
      );
      await attendre(tester, find.byKey(const Key('choix_portee')));
      await attendre(tester, find.byKey(Key('moyenne_$fort')));
    }

    String texte(WidgetTester tester, Key cle) => tester.widget<Text>(find.byKey(cle)).data!;

    testWidgets('formule A : 17,04, mention, décision, admis, aucun avertissement',
        (tester) async {
      await demarrer(tester, FormuleSemestre.a);
      expect(find.byKey(const Key('avertissement_echelle')), findsNothing);
      expect(texte(tester, Key('moyenne_$fort')), '17,04');
      expect(texte(tester, Key('mention_$fort')), 'Très bien');
      expect(texte(tester, Key('moyenne_$faible')), '10,00');
      expect(texte(tester, const Key('stat_admis')), '2 / 0');
      expect(texte(tester, const Key('stat_reussite')), '100,00 %');
      await fin(tester);
    });

    testWidgets('formule B : 16,27, aucun avertissement', (tester) async {
      await demarrer(tester, FormuleSemestre.b);
      expect(find.byKey(const Key('avertissement_echelle')), findsNothing);
      expect(texte(tester, Key('moyenne_$fort')), '16,27');
      expect(texte(tester, Key('mention_$fort')), 'Très bien');
      await fin(tester);
    });

    testWidgets('formule C au semestre : 27,11 non tronqué, avertissement, ni mention ni admis',
        (tester) async {
      await demarrer(tester, FormuleSemestre.c);
      expect(find.byKey(const Key('avertissement_echelle')), findsOneWidget);
      expect(find.textContaining('peuvent dépasser 20'), findsOneWidget);
      expect(texte(tester, Key('moyenne_$fort')), '27,11');
      expect(texte(tester, Key('moyenne_$faible')), '16,67');
      expect(texte(tester, Key('mention_$fort')), '');
      expect(texte(tester, Key('mention_$faible')), '');
      expect(texte(tester, Key('rang_$fort')), contains('1'));
      expect(texte(tester, const Key('stat_admis')), '—');
      expect(texte(tester, const Key('stat_reussite')), '—');
      // Moyenne de la classe : (27,11 + 16,67) / 2 = 21,89, pas plafonnée.
      expect(texte(tester, const Key('stat_moyenne')), '21,89');
      await fin(tester);
    });

    testWidgets('formule C : un mois est sur 20, sans avertissement, avec mention', (tester) async {
      await demarrer(tester, FormuleSemestre.c);
      await tester.tap(find.byKey(const Key('choix_portee')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Novembre').last);
      await tester.pumpAndSettle();
      await attendre(tester, find.byKey(Key('mention_$fort')));
      expect(find.byKey(const Key('avertissement_echelle')), findsNothing);
      expect(texte(tester, Key('moyenne_$fort')), '15,33');
      expect(texte(tester, Key('mention_$fort')), 'Bien');
      expect(texte(tester, const Key('stat_moyenne')), '12,67');
      expect(texte(tester, const Key('stat_admis')), '2 / 0');
      await fin(tester);
    });

    testWidgets('formule C : la vue Classes affiche 21,89 sans taux de réussite', (tester) async {
      await demarrer(tester, FormuleSemestre.c);
      await tester.tap(find.byKey(const Key('vue_classes')));
      await tester.pump();
      await attendre(tester, find.byKey(Key('classe_moyenne_$classeId')));
      expect(find.byKey(const Key('avertissement_echelle')), findsOneWidget);
      expect(texte(tester, Key('classe_moyenne_$classeId')), '21,89');
      expect(texte(tester, Key('classe_reussite_$classeId')), '—');
      await fin(tester);
    });
  });

  group('Paramètres > Résultats', () {
    Future<void> demarrer(WidgetTester tester, {bool archivee = false}) async {
      await ouvrirBase(tester);
      await tester.runAsync(() async {
        final s = etat.services;
        anneeId = (await s.annees.creer('2026-2027', activer: true)).id;
        if (archivee) {
          await s.annees.creer('2027-2028', activer: true);
          await s.annees.archiver(anneeId);
        }
        await etat.charger();
        if (archivee) etat.choisirAnnee(anneeId);
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListenableBuilder(
              listenable: etat,
              builder: (context, _) => OngletResultats(etat: etat),
            ),
          ),
        ),
      );
      await attendre(tester, find.byKey(const Key('formule_A')));
    }

    bool choisie(WidgetTester tester, String code) => find
        .descendant(
          of: find.byKey(Key('formule_$code')),
          matching: find.byIcon(Icons.radio_button_checked),
        )
        .evaluate()
        .isNotEmpty;

    Future<FormuleSemestre> enBase(WidgetTester tester) async =>
        (await tester.runAsync(() => etat.services.configs.lire(anneeId)))!.formuleSemestre;

    Future<void> choisirFormule(WidgetTester tester, String code) async {
      await tester.ensureVisible(find.byKey(Key('formule_$code')));
      await tester.tap(find.byKey(Key('formule_$code')));
      await tester.pump();
    }

    Future<void> enregistrer(WidgetTester tester) async {
      await tester.ensureVisible(find.byKey(const Key('enregistrer_resultats')));
      await tester.tap(find.byKey(const Key('enregistrer_resultats')));
      await tester.pump();
    }

    testWidgets('trois formules proposées, A choisie, exemple de contrôle affiché',
        (tester) async {
      await demarrer(tester);
      expect(find.text('Formule A : moyenne des autres mois'), findsOneWidget);
      expect(find.text('Formule B : somme des autres mois'), findsOneWidget);
      expect(find.text('Formule C : formule littérale ÷ 3'), findsOneWidget);
      expect(choisie(tester, 'A'), isTrue);
      expect(choisie(tester, 'B'), isFalse);
      expect(choisie(tester, 'C'), isFalse);
      final exemple = tester.widget<Text>(find.byKey(const Key('formule_exemple'))).data!;
      expect(exemple, contains('Formule A = 17,04'));
      expect(exemple, contains('Formule B = 16,27'));
      expect(exemple, contains('Formule C = 27,11'));
      expect(find.byKey(const Key('formule_avertissement_c')), findsNothing);
      expect(find.byKey(const Key('resultats_verrouille')), findsNothing);
      await fin(tester);
    });

    testWidgets('choisir C affiche l\'avertissement sur l\'échelle', (tester) async {
      await demarrer(tester);
      await choisirFormule(tester, 'C');
      expect(choisie(tester, 'C'), isTrue);
      expect(choisie(tester, 'A'), isFalse);
      expect(find.byKey(const Key('formule_avertissement_c')), findsOneWidget);
      expect(find.textContaining('peuvent dépasser 20'), findsWidgets);
      expect(await enBase(tester), FormuleSemestre.a, reason: 'rien n\'est enregistré sans clic');
      await fin(tester);
    });

    testWidgets('changer la formule demande confirmation, puis s\'enregistre', (tester) async {
      await demarrer(tester);
      await choisirFormule(tester, 'B');
      await enregistrer(tester);
      await tester.pumpAndSettle();
      expect(find.text('Changer la formule du semestre ?'), findsOneWidget);
      await tester.tap(find.text('Changer la formule'));
      await tester.pump();
      await attendre(tester, find.text('Seuils enregistrés pour cette année scolaire.'));
      expect(await enBase(tester), FormuleSemestre.b);
      await fin(tester);
    });

    testWidgets('annuler la confirmation n\'enregistre rien', (tester) async {
      await demarrer(tester);
      await choisirFormule(tester, 'C');
      await enregistrer(tester);
      await tester.pumpAndSettle();
      expect(find.text('Changer la formule du semestre ?'), findsOneWidget);
      await tester.tap(find.text('Annuler'));
      await tester.pumpAndSettle();
      expect(find.text('Seuils enregistrés pour cette année scolaire.'), findsNothing);
      expect(await enBase(tester), FormuleSemestre.a);
      await fin(tester);
    });

    testWidgets('enregistrer sans changer de formule ne demande aucune confirmation',
        (tester) async {
      await demarrer(tester);
      await tester.ensureVisible(find.byKey(const Key('option_absence_zero')));
      await tester.tap(find.byKey(const Key('option_absence_zero')));
      await tester.pump();
      await enregistrer(tester);
      await attendre(tester, find.text('Seuils enregistrés pour cette année scolaire.'));
      expect(find.text('Changer la formule du semestre ?'), findsNothing);
      expect(await enBase(tester), FormuleSemestre.a);
      await fin(tester);
    });

    testWidgets('« Valeurs par défaut » ne remet pas la formule à A', (tester) async {
      await demarrer(tester);
      await choisirFormule(tester, 'B');
      await tester.ensureVisible(find.byKey(const Key('valeurs_par_defaut')));
      await tester.tap(find.byKey(const Key('valeurs_par_defaut')));
      await tester.pump();
      expect(choisie(tester, 'B'), isTrue);
      await fin(tester);
    });

    testWidgets('année archivée : tout est en lecture seule, rien ne s\'enregistre',
        (tester) async {
      await demarrer(tester, archivee: true);
      expect(find.byKey(const Key('resultats_verrouille')), findsOneWidget);
      await choisirFormule(tester, 'B');
      expect(choisie(tester, 'A'), isTrue, reason: 'le choix est bloqué');
      expect(choisie(tester, 'B'), isFalse);
      final enregistrerBouton = tester.widget<FilledButton>(
        find.byKey(const Key('enregistrer_resultats')),
      );
      expect(enregistrerBouton.onPressed, isNull);
      final defauts = tester.widget<OutlinedButton>(find.byKey(const Key('valeurs_par_defaut')));
      expect(defauts.onPressed, isNull);
      final absence = tester.widget<SwitchListTile>(find.byKey(const Key('option_absence_zero')));
      expect(absence.onChanged, isNull);
      expect(await enBase(tester), FormuleSemestre.a);
      await fin(tester);
    });
  });
}
