import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gesco/platform/dossiers.dart';
import 'package:gesco/platform/plateforme.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory racine;
  late Directory documents;
  late Directory externe;
  late Directory interne;
  var appelsExterne = 0;

  setUp(() {
    racine = Directory.systemTemp.createTempSync('gesco_dossiers_');
    documents = Directory(p.join(racine.path, 'Documents'))..createSync();
    externe = Directory(p.join(racine.path, 'externe'))..createSync();
    interne = Directory(p.join(racine.path, 'interne'))..createSync();
    appelsExterne = 0;
  });
  tearDown(() => racine.deleteSync(recursive: true));

  DossiersGesco construire(
    SystemeHote systeme, {
    RacineDossier? stockageExterne,
  }) =>
      DossiersGesco(
        plateforme: Plateforme(systeme),
        documents: () async => documents,
        stockageExterne: stockageExterne ??
            () async {
              appelsExterne++;
              return externe;
            },
        interne: () async => interne,
      );

  test('Windows : « Documents\\GESCO », sans toucher au stockage externe Android', () async {
    final d = await construire(SystemeHote.windows).documents();
    expect(d.path, p.join(documents.path, 'GESCO'));
    expect(d.existsSync(), isTrue);
    expect(appelsExterne, 0);
  });

  test('Android : le dossier GESCO du stockage de l\'application', () async {
    final d = await construire(SystemeHote.android).documents();
    expect(d.path, p.join(externe.path, 'GESCO'));
    expect(d.existsSync(), isTrue);
    // Pas le dossier « Documents » de l\'application, que le partage et
    // l\'ouverture de fichiers du système ne savent pas atteindre sous Android.
    expect(d.path.startsWith(documents.path), isFalse);
  });

  test('Android sans stockage externe : le dossier interne de l\'application', () async {
    final d = await construire(SystemeHote.android, stockageExterne: () async => null)
        .documents();
    expect(d.path, p.join(interne.path, 'GESCO'));
    expect(d.existsSync(), isTrue);
  });

  test('Android, stockage externe en erreur : le dossier interne', () async {
    final d = await construire(
      SystemeHote.android,
      stockageExterne: () async => throw UnsupportedError('indisponible'),
    ).documents();
    expect(d.path, p.join(interne.path, 'GESCO'));
  });

  test('le dossier existant et son contenu sont conservés', () async {
    final gesco = Directory(p.join(documents.path, 'GESCO'))..createSync();
    final fichier = File(p.join(gesco.path, 'garde.pdf'))..writeAsStringSync('x');
    await construire(SystemeHote.windows).documents();
    expect(fichier.existsSync(), isTrue);
  });
}
