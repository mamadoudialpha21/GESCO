/// Dossier où GESCO enregistre les documents (PDF, classeurs Excel, CSV).
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'plateforme.dart';

typedef RacineDossier = Future<Directory?> Function();

/// Choisit le dossier de base des documents selon le système.
///
/// - PC (Windows, macOS, Linux) : le dossier « Documents » de la personne.
/// - Android : le dossier propre à GESCO sur la mémoire de l'appareil
///   (`Android/data/<application>/files`), à défaut le dossier interne de
///   l'application. Ce sont des dossiers que l'ouverture et le partage de
///   fichiers du système savent atteindre ; le dossier « Documents » de
///   l'application n'en fait pas partie sous Android.
class DossiersGesco {
  DossiersGesco({
    Plateforme? plateforme,
    RacineDossier? documents,
    RacineDossier? stockageExterne,
    RacineDossier? interne,
  })  : _plateforme = plateforme,
        _documents = documents ?? getApplicationDocumentsDirectory,
        _externe = stockageExterne ?? getExternalStorageDirectory,
        _interne = interne ?? getApplicationSupportDirectory;

  final Plateforme? _plateforme;
  final RacineDossier _documents;
  final RacineDossier _externe;
  final RacineDossier _interne;

  Plateforme get _systeme => _plateforme ?? Plateforme.courante;

  /// Dossier de base (avant l'ajout de « GESCO »).
  Future<Directory> base() async {
    if (_systeme.estAndroid) {
      Directory? externe;
      try {
        externe = await _externe();
      } catch (_) {
        externe = null;
      }
      return externe ?? (await _interne())!;
    }
    return (await _documents())!;
  }

  /// Dossier « GESCO » des documents, créé au besoin.
  Future<Directory> documents() async {
    final racine = await base();
    final dossier = Directory(p.join(racine.path, 'GESCO'));
    await dossier.create(recursive: true);
    return dossier;
  }

  /// Dossiers utilisés par l'application.
  static DossiersGesco courants = DossiersGesco();
}
