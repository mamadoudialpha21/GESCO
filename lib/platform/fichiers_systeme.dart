/// Ouverture et partage de fichiers avec les moyens du système.
///
/// - Windows : `cmd /c start`, macOS : `open`, Linux : `xdg-open`.
/// - Android : l'application du système (lecteur PDF, tableur) lancée par le
///   plugin d'ouverture ; s'il n'y en a aucune, la feuille de partage du
///   système (WhatsApp, courriel, Drive, enregistrement ailleurs...).
///
/// Les appels aux plugins et aux commandes passent par des fonctions
/// remplaçables : la logique de choix est ainsi testée sans téléphone.
library;

import 'dart:io';

import 'package:cross_file/cross_file.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';

import 'plateforme.dart';

/// Une commande à lancer (programme et arguments).
class Commande {
  const Commande(this.executable, this.arguments);

  final String executable;
  final List<String> arguments;

  @override
  bool operator ==(Object autre) =>
      autre is Commande &&
      autre.executable == executable &&
      autre.arguments.length == arguments.length &&
      [for (var i = 0; i < arguments.length; i++) arguments[i] == autre.arguments[i]]
          .every((egal) => egal);

  @override
  int get hashCode => Object.hash(executable, Object.hashAll(arguments));

  @override
  String toString() => '$executable ${arguments.join(' ')}';
}

/// Commande qui ouvre [chemin] avec le programme par défaut, ou null si le
/// système n'a pas de commande de ce genre (Android, iOS).
Commande? commandeOuverture(SystemeHote systeme, String chemin) => switch (systeme) {
      // Le premier argument vide est le titre de fenêtre attendu par « start ».
      SystemeHote.windows => Commande('cmd', ['/c', 'start', '', chemin]),
      SystemeHote.macos => Commande('open', [chemin]),
      SystemeHote.linux => Commande('xdg-open', [chemin]),
      _ => null,
    };

/// Type de contenu d'un fichier produit par GESCO, d'après son extension.
String typeMimeDe(String chemin) =>
    switch (p.extension(chemin).toLowerCase()) {
      '.pdf' => 'application/pdf',
      '.xlsx' => 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      '.csv' => 'text/csv',
      '.zip' => 'application/zip',
      '.json' => 'application/json',
      '.png' => 'image/png',
      '.jpg' || '.jpeg' => 'image/jpeg',
      _ => 'application/octet-stream',
    };

/// Résultat de l'ouverture d'un fichier par l'application du système.
enum IssueOuverture { ouvert, aucuneApplication, introuvable, erreur }

typedef LancerCommande = Future<ProcessResult> Function(
  String executable,
  List<String> arguments,
);
typedef OuvrirParPlugin = Future<IssueOuverture> Function(String chemin);
typedef PartagerParPlugin = Future<void> Function(String chemin, String? titre);

Future<IssueOuverture> _ouvrirAvecPlugin(String chemin) async {
  final resultat = await OpenFilex.open(chemin, type: typeMimeDe(chemin));
  return switch (resultat.type) {
    ResultType.done => IssueOuverture.ouvert,
    ResultType.noAppToOpen => IssueOuverture.aucuneApplication,
    ResultType.fileNotFound => IssueOuverture.introuvable,
    _ => IssueOuverture.erreur,
  };
}

Future<void> _partagerAvecPlugin(String chemin, String? titre) async {
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile(chemin, mimeType: typeMimeDe(chemin))],
      title: titre,
      subject: titre,
    ),
  );
}

class FichiersSysteme {
  FichiersSysteme({
    Plateforme? plateforme,
    LancerCommande? lancer,
    OuvrirParPlugin? ouvrirParPlugin,
    PartagerParPlugin? partagerParPlugin,
  })  : _plateforme = plateforme,
        _lancer = lancer ?? Process.run,
        _ouvrirParPlugin = ouvrirParPlugin ?? _ouvrirAvecPlugin,
        _partagerParPlugin = partagerParPlugin ?? _partagerAvecPlugin;

  final Plateforme? _plateforme;
  final LancerCommande _lancer;
  final OuvrirParPlugin _ouvrirParPlugin;
  final PartagerParPlugin _partagerParPlugin;

  /// Utilisé par l'application ; les tests le remplacent.
  static FichiersSysteme courant = FichiersSysteme();

  Plateforme get _systeme => _plateforme ?? Plateforme.courante;

  /// Ouvre un fichier (ou, sur PC, un dossier) avec le programme du système.
  /// Retourne faux si rien n'a pu être ouvert.
  Future<bool> ouvrir(String chemin) async {
    if (_systeme.estMobile) return _ouvrirSurMobile(chemin);
    final commande = commandeOuverture(_systeme.systeme, chemin);
    if (commande == null) return false;
    try {
      final r = await _lancer(commande.executable, commande.arguments);
      return r.exitCode == 0;
    } on ProcessException {
      return false;
    }
  }

  Future<bool> _ouvrirSurMobile(String chemin) async {
    // Un téléphone n'a pas d'explorateur de dossiers à ouvrir depuis GESCO.
    if (FileSystemEntity.isDirectorySync(chemin)) return false;
    try {
      switch (await _ouvrirParPlugin(chemin)) {
        case IssueOuverture.ouvert:
          return true;
        case IssueOuverture.aucuneApplication:
          // Aucune application ne sait lire ce fichier : la feuille de partage
          // permet de l'envoyer ou de l'enregistrer ailleurs.
          return partager(chemin);
        case IssueOuverture.introuvable:
        case IssueOuverture.erreur:
          return false;
      }
    } catch (_) {
      return false;
    }
  }

  /// Affiche la feuille de partage du système pour le fichier. Retourne vrai
  /// si la feuille a pu être affichée (le système ne dit pas toujours si la
  /// personne a ensuite envoyé le fichier).
  Future<bool> partager(String chemin, {String? titre}) async {
    if (!File(chemin).existsSync()) return false;
    try {
      await _partagerParPlugin(chemin, titre ?? p.basename(chemin));
      return true;
    } catch (_) {
      return false;
    }
  }
}
