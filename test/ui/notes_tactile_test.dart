import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gesco/domain/modeles.dart';
import 'package:gesco/platform/plateforme.dart';
import 'package:gesco/ui/notes/periode.dart';

import 'notes_test.dart' show Banc, afficher, caseDe, champ, entree, ouvrir, taper;

/// Saisie des notes au doigt (téléphone, tablette) : clavier numérique et
/// boutons « Absent », « Dispensé », « Effacer », « Suivant ».
void main() {
  late Plateforme ancienne;
  setUp(() => ancienne = Plateforme.courante);
  tearDown(() => Plateforme.courante = ancienne);

  final barre = find.byKey(const Key('barre_saisie_tactile'));
  Finder bouton(String cle) => find.byKey(Key(cle));

  Future<void> toucher(WidgetTester tester, String cle) async {
    await tester.tap(bouton(cle));
    await tester.pump();
    await tester.pump();
    await tester.pump();
  }

  String titre(WidgetTester tester) => tester.widget<Text>(find.byKey(const Key('tactile_titre'))).data!;

  group('sur ordinateur', () {
    testWidgets('pas de boutons sous le tableau et clavier de texte', (tester) async {
      Plateforme.simuler(SystemeHote.windows);
      await afficher(tester);
      await ouvrir(tester, 1, 0);
      expect(champ, findsOneWidget);
      expect(barre, findsNothing);
      // Clavier de texte (lettres A et D permises), pas de clavier numérique.
      expect(
        tester.widget<TextField>(find.byType(TextField)).keyboardType,
        TextInputType.text,
      );
      // L'aide parle toujours des lettres A et D.
      expect(find.textContaining('A = absent, D = dispensé'), findsOneWidget);
    });
  });

  group('sur téléphone', () {
    Future<Banc> telephone(WidgetTester tester) async {
      Plateforme.simuler(SystemeHote.android);
      return afficher(tester, largeur: 360);
    }

    testWidgets('rien tant qu\'aucune case n\'est ouverte', (tester) async {
      await telephone(tester);
      expect(barre, findsNothing);
      expect(find.textContaining('Touchez une case'), findsOneWidget);
      expect(find.textContaining('A = absent'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('une case ouverte : clavier numérique avec virgule et boutons', (tester) async {
      await telephone(tester);
      await ouvrir(tester, 1, 0);
      expect(champ, findsOneWidget);
      expect(barre, findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).keyboardType,
        const TextInputType.numberWithOptions(decimal: true),
      );
      expect(titre(tester), 'BARRY Ibrahima · Maths');
      expect(tester.takeException(), isNull);
    });

    testWidgets('les boutons font au moins 48 px (doigt)', (tester) async {
      await telephone(tester);
      await ouvrir(tester, 1, 0);
      for (final cle in [
        'tactile_absent',
        'tactile_dispense',
        'tactile_effacer',
        'tactile_precedent',
        'tactile_suivant',
      ]) {
        final taille = tester.getSize(bouton(cle));
        expect(taille.height, greaterThanOrEqualTo(48), reason: cle);
        expect(taille.width, greaterThanOrEqualTo(48), reason: cle);
      }
    });

    testWidgets('« Absent » enregistre ABS (jamais zéro) et passe à l\'élève suivant',
        (tester) async {
      final banc = await telephone(tester);
      await ouvrir(tester, 1, 0);
      await toucher(tester, 'tactile_absent');

      expect(banc.appels, hasLength(1));
      final a = banc.appels.single;
      expect([a.inscriptionId, a.matiereId, a.mois], [2, 1, 10]);
      expect(a.saisie!.etat, EtatNote.absent);
      expect(a.saisie!.centiemes, isNull);
      expect(find.descendant(of: caseDe(1, 0), matching: find.text('ABS')), findsOneWidget);
      // La case de l'élève suivant est ouverte, la barre reste affichée.
      expect(champ, findsOneWidget);
      expect(titre(tester), 'CAMARA Fatoumata · Maths');
    });

    testWidgets('« Dispensé » enregistre DISP', (tester) async {
      final banc = await telephone(tester);
      await ouvrir(tester, 1, 1);
      await toucher(tester, 'tactile_dispense');
      expect(banc.appels.single.saisie!.etat, EtatNote.dispense);
      expect(find.descendant(of: caseDe(1, 1), matching: find.text('DISP')), findsOneWidget);
    });

    testWidgets('« Suivant » valide le texte tapé puis passe à l\'élève suivant',
        (tester) async {
      final banc = await telephone(tester);
      await ouvrir(tester, 1, 0);
      await taper(tester, '15,5');
      await toucher(tester, 'tactile_suivant');
      expect(banc.appels.single.saisie!.centiemes, 1550);
      expect(find.descendant(of: caseDe(1, 0), matching: find.text('15,50')), findsOneWidget);
      expect(titre(tester), 'CAMARA Fatoumata · Maths');
    });

    testWidgets('« Précédent » remonte à l\'élève du dessus', (tester) async {
      final banc = await telephone(tester);
      await ouvrir(tester, 1, 0);
      await taper(tester, '11');
      await toucher(tester, 'tactile_precedent');
      expect(banc.appels.single.saisie!.centiemes, 1100);
      expect(titre(tester), 'DIALLO Aminata · Maths');
    });

    testWidgets('« Effacer » vide une case remplie, ferme la saisie et masque les boutons',
        (tester) async {
      final banc = await telephone(tester);
      // Aminata a 14,00 en maths au départ.
      await ouvrir(tester, 0, 0);
      await toucher(tester, 'tactile_effacer');
      expect(banc.appels, hasLength(1));
      expect(banc.appels.single.inscriptionId, 1);
      expect(banc.appels.single.saisie, isNull);
      expect(champ, findsNothing);
      expect(barre, findsNothing);
    });

    testWidgets('un appui sur un bouton ne referme pas la case avant d\'agir', (tester) async {
      final banc = await telephone(tester);
      await ouvrir(tester, 2, 0);
      await taper(tester, '8');
      // Un seul enregistrement : celui du bouton, pas un enregistrement dû à la
      // perte du focus suivi d'un second.
      await toucher(tester, 'tactile_suivant');
      expect(banc.appels, hasLength(1));
      expect(banc.appels.single.saisie!.centiemes, 800);
    });

    testWidgets('la touche Entrée du clavier fonctionne toujours', (tester) async {
      final banc = await telephone(tester);
      await ouvrir(tester, 1, 0);
      await taper(tester, '12,5');
      await entree(tester);
      expect(banc.appels.single.saisie!.centiemes, 1250);
    });

    testWidgets('une saisie refusée laisse la case ouverte avec son message', (tester) async {
      final banc = await telephone(tester);
      await ouvrir(tester, 1, 0);
      await taper(tester, '25');
      await toucher(tester, 'tactile_suivant');
      expect(banc.appels, isEmpty);
      expect(champ, findsOneWidget);
      expect(barre, findsOneWidget);
    });

    testWidgets('en lecture seule (trimestre), aucun bouton de saisie', (tester) async {
      Plateforme.simuler(SystemeHote.android);
      await afficher(tester, largeur: 360, periode: const Periode.trimestre(1));
      expect(barre, findsNothing);
      expect(find.textContaining('Touchez une case'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('sur tablette (Android, écran large)', () {
    testWidgets('mêmes boutons de saisie', (tester) async {
      Plateforme.simuler(SystemeHote.android);
      await afficher(tester, largeur: 800);
      await ouvrir(tester, 1, 0);
      expect(barre, findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
