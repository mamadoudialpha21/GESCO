import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart' hide Evaluation;
import 'package:gesco/data/modeles_donnees.dart';
import 'package:gesco/data/modeles_notation.dart';
import 'package:gesco/domain/calendrier.dart';
import 'package:gesco/ui/evaluations/dialogue_evaluation.dart';

/// Mois proposés pour une évaluation : ceux du calendrier du cycle de la classe.
void main() {
  const matieres = [
    MatiereClasse(id: 1, classeId: 10, nom: 'Maths', coefficient: 100, ordre: 1),
  ];

  Future<void> ouvrir(
    WidgetTester tester, {
    Calendrier? calendrier,
    int mois = 12,
    Evaluation? existante,
  }) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DialogueEvaluation(
            matieres: matieres,
            moisInitial: mois,
            calendrier: calendrier,
            existante: existante,
          ),
        ),
      ),
    );
    await tester.pump();
  }

  /// Libellés des mois de la liste « Mois ».
  List<String> moisProposes(WidgetTester tester) {
    final liste = tester.widget<DropdownButton<int>>(find.byKey(const Key('choix_mois')));
    return [for (final item in liste.items!) (item.child as Text).data!];
  }

  testWidgets('primaire : seulement décembre, mars et juin', (tester) async {
    await ouvrir(tester, calendrier: Calendrier.compositions);
    final mois = moisProposes(tester);
    expect(mois, hasLength(3));
    expect(mois[0], startsWith('Décembre'));
    expect(mois[1], startsWith('Mars'));
    expect(mois[2], startsWith('Juin'));
  });

  testWidgets('collège : octobre à juin, janvier et juin portent la composition',
      (tester) async {
    await ouvrir(tester, calendrier: Calendrier.semestresCompo, mois: 11);
    final mois = moisProposes(tester);
    expect(mois, hasLength(9));
    expect(mois.first, 'Octobre');
    expect(mois, contains('Janvier (Compo 1)'));
    expect(mois, contains('Juin (Compo 2)'));
  });

  testWidgets('sans calendrier : les neuf mois, comme avant', (tester) async {
    await ouvrir(tester, mois: 11);
    expect(moisProposes(tester), hasLength(9));
  });

  testWidgets('une évaluation existante dans un autre mois garde son mois dans la liste',
      (tester) async {
    await ouvrir(
      tester,
      calendrier: Calendrier.compositions,
      mois: 11,
      existante: const Evaluation(
        id: 5,
        classeId: 10,
        matiereId: 1,
        mois: 11,
        type: TypeEvaluation.evaluation,
        titre: 'Devoir',
      ),
    );
    final mois = moisProposes(tester);
    expect(mois, hasLength(4));
    expect(mois, contains('Novembre'));
    expect(tester.takeException(), isNull);
  });
}
