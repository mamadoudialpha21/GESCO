import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../domain/modeles.dart';
import '../../domain/permissions.dart';
import '../controle.dart';
import '../erreurs.dart';

/// Seuils de mentions et de décisions, enregistrés séparément pour chaque
/// année scolaire : les modifier ne change pas les résultats des années
/// passées.
class ConfigResultatsDepot {
  ConfigResultatsDepot(this._db, {this.controle = Controle.aucun});

  final Database _db;
  final Controle controle;

  /// Configuration de l'année. Si aucune n'a été enregistrée, les valeurs par
  /// défaut sont retournées.
  Future<ConfigResultats> lire(int anneeId) async {
    final lignes = await _db.query(
      'config_resultats',
      where: 'annee_id = ?',
      whereArgs: [anneeId],
    );
    if (lignes.isEmpty) return ConfigResultats.defaut;
    try {
      return ConfigResultats.fromJsonString(lignes.first['json'] as String);
    } catch (_) {
      throw const ErreurGesco(
        'La configuration des mentions et décisions de cette année est '
        'illisible. Restaurez une sauvegarde ou réenregistrez les seuils.',
      );
    }
  }

  /// Enregistre la configuration après validation. Si elle contient des
  /// erreurs, rien n'est modifié et une [ErreurGesco] liste les problèmes.
  ///
  /// Une année archivée n'est jamais modifiée : ses seuils, ses règles de calcul
  /// et la formule du semestre sont refusés tant que l'année n'est pas rouverte
  /// (changer l'un d'eux recalculerait mentions, décisions et moyennes des
  /// bulletins déjà archivés).
  Future<void> enregistrer(int anneeId, ConfigResultats config) async {
    controle.exiger(Permission.parametresGerer, 'modifier les seuils et mentions');
    final archivee = await _db.query(
      'annee_scolaire',
      columns: ['id'],
      where: 'id = ? AND archivee = 1',
      whereArgs: [anneeId],
    );
    if (archivee.isNotEmpty) {
      throw const ErreurGesco(
        'Cette année scolaire est archivée : ses seuils, ses règles de calcul et sa '
        'formule du semestre ne peuvent plus être modifiés. Rouvrez l\'année '
        '(Paramètres > Années scolaires) pour les changer.',
      );
    }
    final erreurs = config.erreurs();
    if (erreurs.isNotEmpty) {
      throw ErreurGesco(erreurs.join('\n'));
    }
    final avant = await lire(anneeId);
    final formuleChangee = avant.formuleSemestre != config.formuleSemestre;
    await _db.insert(
      'config_resultats',
      {'annee_id': anneeId, 'json': config.toJsonString()},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await controle.noter(
      'modification',
      'seuils',
      id: anneeId,
      details: formuleChangee
          ? 'formule du semestre : ${avant.formuleSemestre.code} → '
              '${config.formuleSemestre.code}'
          : '',
    );
  }
}
