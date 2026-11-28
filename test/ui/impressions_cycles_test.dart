import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart' hide Evaluation;
import 'package:gesco/app/etat_app.dart';
import 'package:gesco/app/services.dart';
import 'package:gesco/app/session.dart';
import 'package:gesco/data/gesco_database.dart';
import 'package:gesco/data/modeles_donnees.dart';
import 'package:gesco/domain/modeles.dart';
import 'package:gesco/ui/resultats/page_resultats.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../documents/exemples.dart' as exemples;

void main() {
  sqfliteFfiInit();

  late GescoDatabase gdb;
  late EtatApp etat;
  late Directory dossier;
  final ouverts = <String>[];
  var ouvertureReussie = true;

  Future<bool> ouvreur(String chemin) async {
    ouverts.add(chemin);
    return ouvertureReussie;
  }

  Future<void> demarrer(WidgetTester tester, {Session? session}) async {
    tester.view.physicalSize = const Size(1500, 2800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    ouverts.clear();
    ouvertureReussie = true;
    dossier = Directory.systemTemp.createTempSync('gesco_impressions_cycles_');
    addTearDown(() {
      if (dossier.existsSync()) dossier.deleteSync(recursive: true);
    });

    gdb = (await tester.runAsync(() => GescoDatabase.ouvrir(
          fabrique: databaseFactoryFfi,
          chemin: inMemoryDatabasePath,
        )))!;
    final admin = Services(gdb, session: Session.sansControle(), iterations: 2);
    await tester.runAsync(() async {
      await admin.etablissements.enregistrer(const Etablissement(nom: 'Groupe Scolaire Test'));
      final annee = await admin.annees.creer('2026-2027', activer: true);
      // Calendriers par défaut : compositions au primaire, semestres au collège.
      final college = await admin.classes.creer(anneeId: annee.id, nom: '7e A', niveauCode: 7);
      final primaire = await admin.classes.creer(anneeId: annee.id, nom: 'CE1 B', niveauCode: 3);
      final maths =
          (await admin.matieres.ajouter(classeId: college.id, nom: 'Maths', coefficient: 200)).id;
      final francais =
          (await admin.matieres.ajouter(classeId: college.id, nom: 'Français', coefficient: 100)).id;
      final calcul =
          (await admin.matieres.ajouter(classeId: primaire.id, nom: 'Calcul', coefficient: 100)).id;
      final lecture =
          (await admin.matieres.ajouter(classeId: primaire.id, nom: 'Lecture', coefficient: 100)).id;
      Future<int> inscrire(String matricule, String nom, String prenom, String sexe, int classe) =>
          admin.eleves.inscrire(
            Eleve(matricule: matricule, nom: nom, prenom: prenom, sexe: sexe),
            anneeId: annee.id,
            classeId: classe,
          );
      Future<void> note(int inscription, int matiere, int mois, int centiemes) =>
          admin.notes.enregistrer(
            inscriptionId: inscription,
            matiereId: matiere,
            mois: mois,
            saisie: Saisie.valeur(centiemes),
          );
      final barry = await inscrire('2026-0001', 'BARRY', 'Mamadou', 'M', college.id);
      final diallo = await inscrire('2026-0002', 'DIALLO', 'Aminata', 'F', college.id);
      final camara = await inscrire('2026-0003', 'CAMARA', 'Fatou', 'F', college.id);
      // BARRY et DIALLO ont toute l'année ; CAMARA seulement octobre à janvier.
      for (final mois in [10, 11, 12, 1, 2, 3, 4, 5, 6]) {
        await note(barry, maths, mois, 1400 + mois * 20);
        await note(barry, francais, mois, 1200 + mois * 10);
        await note(diallo, maths, mois, 1000 + mois * 30);
        await note(diallo, francais, mois, 1500 - mois * 10);
        if (mois == 10 || mois == 11 || mois == 12 || mois == 1) {
          await note(camara, maths, mois, 900 + mois * 10);
          await note(camara, francais, mois, 1100);
        }
      }
      final alpha = await inscrire('2026-0101', 'BAH', 'Alpha', 'M', primaire.id);
      final mariam = await inscrire('2026-0102', 'SYLLA', 'Mariam', 'F', primaire.id);
      for (final mois in [12, 3, 6]) {
        await note(alpha, calcul, mois, 1300 + mois * 10);
        await note(alpha, lecture, mois, 1500);
        await note(mariam, calcul, mois, 1700 - mois * 10);
        await note(mariam, lecture, mois, 1100 + mois * 10);
      }
    });
    etat = EtatApp(
      session == null ? admin : Services(gdb, session: session, iterations: 2),
      chemin: 'en mémoire',
    );
    await tester.runAsync(() => etat.charger());
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: etat,
            builder: (context, _) => PageResultats(
              etat: etat,
              allerAuxParametres: () {},
              maintenant: () => DateTime(2026, 12, 20),
              ouvreur: ouvreur,
              dossierDocuments: dossier,
              chargerPolices: () async => exemples.polices(),
            ),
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

  Future<void> fin(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() => gdb.fermer());
  }

  Future<void> choisir(WidgetTester tester, String cleListe, String libelle) async {
    await tester.tap(find.byKey(Key(cleListe)));
    await tester.pumpAndSettle();
    await tester.tap(find.text(libelle).last);
    await tester.pumpAndSettle();
  }

  Future<void> ouvrirOnglet(WidgetTester tester) async {
    await attendre(tester, find.byKey(const Key('vue_bulletins')));
    await tester.tap(find.byKey(const Key('vue_bulletins')));
    await tester.pump();
    await attendre(tester, find.byKey(const Key('generer_bulletins')));
  }

  String texte(WidgetTester tester, String cle) =>
      tester.widget<Text>(find.byKey(Key(cle))).data!;

  String cheminAffiche(WidgetTester tester) {
    final selectable = tester.widget<SelectableText>(find.byKey(const Key('dernier_chemin')));
    return selectable.data!;
  }

  void verifierPdfEnregistre(WidgetTester tester, {required String commencePar}) {
    final chemin = cheminAffiche(tester);
    final fichier = File(chemin);
    expect(fichier.existsSync(), isTrue);
    expect(fichier.parent.path, dossier.path);
    expect(fichier.uri.pathSegments.last, startsWith(commencePar));
    expect(fichier.uri.pathSegments.last, endsWith('.pdf'));
    expect(String.fromCharCodes(fichier.readAsBytesSync().take(5)), '%PDF-');
    expect(ouverts, [chemin]);
    // Aucun fichier temporaire ne reste dans le dossier.
    expect(dossier.listSync().every((e) => !e.path.endsWith('.tmp')), isTrue);
  }

  /// Produit un document et attend qu'il soit enregistré : le rappel du dernier
  /// document existe déjà après la première édition, on attend donc que son
  /// chemin change.
  Future<void> produireEtAttendre(
    WidgetTester tester,
    String cleBouton,
    String description,
  ) async {
    ouverts.clear();
    final avant =
        find.byKey(const Key('dernier_chemin')).evaluate().isEmpty ? null : cheminAffiche(tester);
    await tester.tap(find.byKey(Key(cleBouton)));
    await tester.pump();
    for (var i = 0; i < 80; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 100));
      if (find.byKey(const Key('dernier_chemin')).evaluate().isNotEmpty &&
          cheminAffiche(tester) != avant) {
        break;
      }
    }
    expect(texte(tester, 'dernier_description'), description);
  }

  Future<void> classe(WidgetTester tester, String nom) async {
    await choisir(tester, 'choix_classe', nom);
    await attendre(tester, find.byKey(const Key('choix_portee')));
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<void> periode(WidgetTester tester, String libelle) async {
    await choisir(tester, 'choix_portee', libelle);
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('collège, semestre 1 : bulletins de toute la classe, d\'un élève et classement',
      (tester) async {
    await demarrer(tester);
    await ouvrirOnglet(tester);
    await classe(tester, '7e A');
    await periode(tester, 'Semestre 1');
    expect(texte(tester, 'bulletin_type'), 'Bulletin de période · Semestre 1');

    await produireEtAttendre(
        tester, 'generer_bulletins', '3 bulletins de la classe 7e A · 3 pages');
    verifierPdfEnregistre(tester, commencePar: 'Bulletins_7e_A_');

    await choisir(tester, 'choix_eleve_bulletin', 'DIALLO Aminata');
    await produireEtAttendre(
        tester, 'generer_bulletins', 'Bulletin de DIALLO Aminata · 1 page');
    verifierPdfEnregistre(tester, commencePar: 'Bulletin_DIALLO_Aminata_');

    await produireEtAttendre(
        tester, 'generer_classement', 'Classement de la classe 7e A · 1 page');
    verifierPdfEnregistre(tester, commencePar: 'Classement_7e_A_');
    await fin(tester);
  });

  testWidgets('collège : classement par mois, composition de janvier comprise', (tester) async {
    await demarrer(tester);
    await ouvrirOnglet(tester);
    await classe(tester, '7e A');
    for (final mois in ['Novembre', 'Janvier (Compo 1)']) {
      await periode(tester, mois);
      expect(texte(tester, 'bulletin_type'), startsWith('Bulletin mensuel'), reason: mois);
      await produireEtAttendre(
          tester, 'generer_classement', 'Classement de la classe 7e A · 1 page');
      verifierPdfEnregistre(tester, commencePar: 'Classement_7e_A_');
      await produireEtAttendre(
          tester, 'generer_bulletins', '3 bulletins de la classe 7e A · 3 pages');
      verifierPdfEnregistre(tester, commencePar: 'Bulletins_7e_A_');
    }
    await fin(tester);
  });

  testWidgets('collège, année : bulletins annuels de la classe et résultats annuels',
      (tester) async {
    await demarrer(tester);
    await ouvrirOnglet(tester);
    await classe(tester, '7e A');
    await periode(tester, 'Année entière');
    expect(texte(tester, 'bulletin_type'), startsWith('Bulletin annuel'));

    await produireEtAttendre(
        tester, 'generer_bulletins', '3 bulletins de la classe 7e A · 3 pages');
    verifierPdfEnregistre(tester, commencePar: 'Bulletins_7e_A_');
    await produireEtAttendre(
        tester, 'generer_resultats_annuels', 'Résultats annuels de la classe 7e A · 1 page');
    verifierPdfEnregistre(tester, commencePar: 'Resultats_annuels_7e_A_');
    await fin(tester);
  });

  testWidgets('primaire : bulletin et classement par composition, puis note finale',
      (tester) async {
    await demarrer(tester);
    await ouvrirOnglet(tester);
    // CE1 B est la première classe de la liste (niveau le plus bas).
    await periode(tester, 'Compo 1 (décembre)');
    expect(texte(tester, 'bulletin_type'), 'Bulletin de période · Compo 1 (décembre)');
    await produireEtAttendre(
        tester, 'generer_bulletins', '2 bulletins de la classe CE1 B · 2 pages');
    verifierPdfEnregistre(tester, commencePar: 'Bulletins_CE1_B_');

    await produireEtAttendre(
        tester, 'generer_classement', 'Classement de la classe CE1 B · 1 page');
    verifierPdfEnregistre(tester, commencePar: 'Classement_CE1_B_');

    await periode(tester, 'Année entière');
    expect(texte(tester, 'bulletin_type'), startsWith('Bulletin annuel'));
    await produireEtAttendre(
        tester, 'generer_bulletins', '2 bulletins de la classe CE1 B · 2 pages');
    verifierPdfEnregistre(tester, commencePar: 'Bulletins_CE1_B_');
    await fin(tester);
  });
}
