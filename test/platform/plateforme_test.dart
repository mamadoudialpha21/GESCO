import 'package:flutter_test/flutter_test.dart';
import 'package:gesco/platform/fichiers_systeme.dart';
import 'package:gesco/platform/plateforme.dart';

void main() {
  group('Système détecté', () {
    test('noms donnés par Platform.operatingSystem', () {
      expect(systemeDepuisNom('windows'), SystemeHote.windows);
      expect(systemeDepuisNom('android'), SystemeHote.android);
      expect(systemeDepuisNom('linux'), SystemeHote.linux);
      expect(systemeDepuisNom('macos'), SystemeHote.macos);
      expect(systemeDepuisNom('ios'), SystemeHote.ios);
      expect(systemeDepuisNom('fuchsia'), SystemeHote.autre);
    });

    test('un téléphone ne propose pas « Ouvrir le dossier » mais propose « Partager »', () {
      const android = Plateforme(SystemeHote.android);
      expect(android.estMobile, isTrue);
      expect(android.peutOuvrirDossier, isFalse);
      expect(android.peutPartager, isTrue);
    });

    test('un PC propose « Ouvrir le dossier » et pas « Partager »', () {
      for (final s in [SystemeHote.windows, SystemeHote.macos, SystemeHote.linux]) {
        final pc = Plateforme(s);
        expect(pc.estMobile, isFalse, reason: '$s');
        expect(pc.peutOuvrirDossier, isTrue, reason: '$s');
        expect(pc.peutPartager, isFalse, reason: '$s');
      }
    });

    test('simuler remplace la plateforme courante et rend l\'ancienne', () {
      final ancienne = Plateforme.simuler(SystemeHote.android);
      addTearDown(() => Plateforme.courante = ancienne);
      expect(Plateforme.courante.estAndroid, isTrue);
    });
  });

  group('Commande d\'ouverture', () {
    const chemin = r'C:\Users\Alpha\Documents\GESCO\bulletin.pdf';

    test('Windows : cmd /c start avec un titre vide', () {
      expect(
        commandeOuverture(SystemeHote.windows, chemin),
        const Commande('cmd', ['/c', 'start', '', chemin]),
      );
    });

    test('macOS : open', () {
      expect(commandeOuverture(SystemeHote.macos, '/a/b.pdf'), const Commande('open', ['/a/b.pdf']));
    });

    test('Linux : xdg-open', () {
      expect(
        commandeOuverture(SystemeHote.linux, '/a/b.pdf'),
        const Commande('xdg-open', ['/a/b.pdf']),
      );
    });

    test('Android et iOS : aucune commande (xdg-open n\'existe pas sur un téléphone)', () {
      expect(commandeOuverture(SystemeHote.android, '/a/b.pdf'), isNull);
      expect(commandeOuverture(SystemeHote.ios, '/a/b.pdf'), isNull);
    });
  });

  test('type de contenu d\'après l\'extension', () {
    expect(typeMimeDe('/x/Bulletin.PDF'), 'application/pdf');
    expect(
      typeMimeDe('/x/notes.xlsx'),
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    );
    expect(typeMimeDe('/x/notes.csv'), 'text/csv');
    expect(typeMimeDe('/x/sauvegarde.zip'), 'application/zip');
    expect(typeMimeDe('/x/inconnu.abc'), 'application/octet-stream');
    expect(typeMimeDe('/x/sans_extension'), 'application/octet-stream');
  });
}
