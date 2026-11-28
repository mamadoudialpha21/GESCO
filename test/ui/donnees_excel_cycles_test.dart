import 'package:flutter_test/flutter_test.dart';
import 'package:gesco/app/etat_app.dart';
import 'package:gesco/app/services.dart';
import 'package:gesco/app/session.dart';
import 'package:gesco/data/gesco_database.dart';
import 'package:gesco/ui/excel/donnees_excel.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Listes de périodes de la page Fichiers Excel quand l'école a plusieurs cycles.
void main() {
  sqfliteFfiInit();

  late GescoDatabase gdb;

  tearDown(() async => gdb.fermer());

  Future<DonneesExcel> charger(List<(String, int)> classes) async {
    gdb = await GescoDatabase.ouvrir(
      fabrique: databaseFactoryFfi,
      chemin: inMemoryDatabasePath,
    );
    final s = Services(gdb, session: Session.sansControle(), iterations: 2);
    final annee = await s.annees.creer('2026-2027', activer: true);
    for (final (nom, niveau) in classes) {
      await s.classes.creer(anneeId: annee.id, nom: nom, niveauCode: niveau);
    }
    final etat = EtatApp(s, chemin: 'en mémoire');
    await etat.charger();
    return DonneesExcel.charger(etat);
  }

  String libelle(DonneesExcel d, String cle) => d.periodes.firstWhere((p) => p.$1 == cle).$2;

  test('primaire et collège : une même clé nomme la période de chaque cycle', () async {
    final d = await charger([('CE1 B', 3), ('7e A', 7)]);
    for (final nom in ['Compo 1 (décembre)', 'Semestre 1']) {
      expect(libelle(d, 't1'), contains(nom));
    }
    expect(libelle(d, 't1'), contains(' / '));
    for (final nom in ['Compo 2 (mars)', 'Semestre 2']) {
      expect(libelle(d, 't2'), contains(nom));
    }
    // t3 n'existe qu'au primaire.
    expect(libelle(d, 't3'), 'Compo 3 (juin)');
    expect(d.etendues.map((e) => e.$1), containsAll(['t1', 't2', 't3', 'annee', 'm11']));
  });

  test('un seul cycle : le libellé reste simple', () async {
    final d = await charger([('7e A', 7), ('8e A', 8)]);
    expect(d.periodes.map((p) => p.$2), ['Semestre 1', 'Semestre 2']);
  });
}
