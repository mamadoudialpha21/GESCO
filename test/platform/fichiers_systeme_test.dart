import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gesco/platform/fichiers_systeme.dart';
import 'package:gesco/platform/plateforme.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory dossier;
  late File pdf;

  setUp(() {
    dossier = Directory.systemTemp.createTempSync('gesco_fichiers_');
    pdf = File(p.join(dossier.path, 'Bulletin.pdf'))..writeAsBytesSync([1, 2, 3]);
  });
  tearDown(() => dossier.deleteSync(recursive: true));

  /// Enregistre ce que la couche système a été chargée de faire.
  late List<String> commandes;
  late List<String> ouvertures;
  late List<(String, String?)> partages;

  FichiersSysteme construire(
    SystemeHote systeme, {
    int sortie = 0,
    IssueOuverture issue = IssueOuverture.ouvert,
    bool pluginEnErreur = false,
    bool partageEnErreur = false,
    bool lancementImpossible = false,
  }) {
    commandes = [];
    ouvertures = [];
    partages = [];
    return FichiersSysteme(
      plateforme: Plateforme(systeme),
      lancer: (exe, args) async {
        commandes.add('$exe ${args.join(' ')}');
        if (lancementImpossible) throw ProcessException(exe, args, 'introuvable');
        return ProcessResult(0, sortie, '', '');
      },
      ouvrirParPlugin: (chemin) async {
        ouvertures.add(chemin);
        if (pluginEnErreur) throw Exception('plugin');
        return issue;
      },
      partagerParPlugin: (chemin, titre) async {
        partages.add((chemin, titre));
        if (partageEnErreur) throw Exception('partage');
      },
    );
  }

  group('PC', () {
    test('Windows lance « cmd /c start » et rend vrai si la commande réussit', () async {
      final f = construire(SystemeHote.windows);
      expect(await f.ouvrir(pdf.path), isTrue);
      expect(commandes, ['cmd /c start  ${pdf.path}']);
      expect(ouvertures, isEmpty);
    });

    test('rend faux si la commande échoue ou n\'existe pas', () async {
      expect(await construire(SystemeHote.linux, sortie: 3).ouvrir(pdf.path), isFalse);
      expect(
        await construire(SystemeHote.linux, lancementImpossible: true).ouvrir(pdf.path),
        isFalse,
      );
    });

    test('Linux lance xdg-open, macOS open', () async {
      await construire(SystemeHote.linux).ouvrir(pdf.path);
      expect(commandes, ['xdg-open ${pdf.path}']);
      await construire(SystemeHote.macos).ouvrir(dossier.path);
      expect(commandes, ['open ${dossier.path}']);
    });

    test('un dossier s\'ouvre sur PC', () async {
      final f = construire(SystemeHote.windows);
      expect(await f.ouvrir(dossier.path), isTrue);
      expect(commandes, hasLength(1));
    });
  });

  group('Android', () {
    test('n\'appelle jamais xdg-open : le fichier est confié à l\'application du système',
        () async {
      final f = construire(SystemeHote.android);
      expect(await f.ouvrir(pdf.path), isTrue);
      expect(ouvertures, [pdf.path]);
      expect(commandes, isEmpty);
      expect(partages, isEmpty);
    });

    test('aucune application pour ce fichier : la feuille de partage s\'ouvre', () async {
      final f = construire(SystemeHote.android, issue: IssueOuverture.aucuneApplication);
      expect(await f.ouvrir(pdf.path), isTrue);
      expect(ouvertures, [pdf.path]);
      expect(partages, [(pdf.path, 'Bulletin.pdf')]);
      expect(commandes, isEmpty);
    });

    test('aucune application et partage impossible : faux', () async {
      final f = construire(
        SystemeHote.android,
        issue: IssueOuverture.aucuneApplication,
        partageEnErreur: true,
      );
      expect(await f.ouvrir(pdf.path), isFalse);
    });

    test('fichier introuvable ou erreur du système : faux, sans partage', () async {
      expect(
        await construire(SystemeHote.android, issue: IssueOuverture.introuvable).ouvrir(pdf.path),
        isFalse,
      );
      expect(partages, isEmpty);
      expect(
        await construire(SystemeHote.android, issue: IssueOuverture.erreur).ouvrir(pdf.path),
        isFalse,
      );
    });

    test('exception du plugin : faux, jamais d\'exception', () async {
      final f = construire(SystemeHote.android, pluginEnErreur: true);
      expect(await f.ouvrir(pdf.path), isFalse);
    });

    test('un dossier ne s\'ouvre pas sur un téléphone', () async {
      final f = construire(SystemeHote.android);
      expect(await f.ouvrir(dossier.path), isFalse);
      expect(ouvertures, isEmpty);
      expect(commandes, isEmpty);
    });
  });

  group('Partage', () {
    test('transmet le chemin et le titre à la feuille de partage', () async {
      final f = construire(SystemeHote.android);
      expect(await f.partager(pdf.path, titre: 'Bulletins 10e A'), isTrue);
      expect(partages, [(pdf.path, 'Bulletins 10e A')]);
    });

    test('sans titre, le nom du fichier sert de titre', () async {
      final f = construire(SystemeHote.android);
      await f.partager(pdf.path);
      expect(partages.single.$2, 'Bulletin.pdf');
    });

    test('fichier inexistant : faux, rien n\'est partagé', () async {
      final f = construire(SystemeHote.android);
      expect(await f.partager(p.join(dossier.path, 'absent.pdf')), isFalse);
      expect(partages, isEmpty);
    });

    test('erreur du système : faux', () async {
      final f = construire(SystemeHote.android, partageEnErreur: true);
      expect(await f.partager(pdf.path), isFalse);
    });
  });
}
