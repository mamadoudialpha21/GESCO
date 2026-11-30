import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../domain/historique_coefficients.dart';
import '../../domain/periodes.dart';
import '../../domain/permissions.dart';
import '../controle.dart';
import '../erreurs.dart';
import '../modeles_donnees.dart';
import 'aides.dart';
import 'historique_coefficients_depot.dart';

/// Matières et coefficients d'une classe.
///
/// Chaque classe a ses propres matières, en nombre libre (aucune limite
/// artificielle). Les coefficients sont en centièmes (2,5 -> 250) et
/// modifiables à tout moment : les notes brutes ne sont jamais touchées.
class MatiereDepot {
  MatiereDepot(this._db, {this.controle = Controle.aucun});

  final Database _db;
  final Controle controle;

  static const int coefficientMax = 9999;

  static MatiereClasse _depuis(
    Map<String, Object?> l, [
    List<VersionCoef> anciennes = const [],
  ]) =>
      MatiereClasse(
        id: l['id'] as int,
        classeId: l['classe_id'] as int,
        nom: l['nom'] as String,
        coefficient: l['coefficient'] as int,
        ordre: l['ordre'] as int,
        bareme: (l['bareme'] as int?) ?? 20,
        facultative: ((l['facultative'] as int?) ?? 0) == 1,
        enseignantId: l['enseignant_id'] as int?,
        archivee: ((l['archivee'] as int?) ?? 0) == 1,
        anciennes: anciennes,
      );

  /// Matières d'une classe, dans l'ordre d'affichage, avec l'historique de
  /// leur coefficient (valeurs en vigueur avant un changement en cours d'année).
  Future<List<MatiereClasse>> lister(int classeId) async {
    final lignes = await _db.query(
      'matiere_classe',
      where: 'classe_id = ?',
      whereArgs: [classeId],
      orderBy: 'ordre, id',
    );
    final historique = await HistoriqueCoefficients.lireClasse(_db, classeId);
    return [for (final l in lignes) _depuis(l, historique[l['id'] as int] ?? const [])];
  }

  /// Premier mois (numéro civil) où le coefficient de la matière peut
  /// commencer à changer : le mois qui suit le dernier mois déjà noté (notes
  /// ou évaluations) ou verrouillé. Octobre si rien n'est noté ; null si tous
  /// les mois le sont (le coefficient ne peut plus changer dans cette classe).
  Future<int?> premierMoisCoefficientModifiable(int matiereId) async {
    final rang = await HistoriqueCoefficients.premierRangLibre(_db, matiereId);
    return rang >= HistoriqueCoefficients.nbMois ? null : moisScolaires[rang];
  }

  /// Nombre de notes (mensuelles et d'évaluations, toutes périodes)
  /// enregistrées pour une matière.
  Future<int> nbNotes(int matiereId) => _nbNotes(_db, matiereId);

  static Future<int> _nbNotes(DatabaseExecutor db, int matiereId) async {
    final mensuelles = await compter(
      db,
      'SELECT COUNT(*) FROM note WHERE matiere_id = ?',
      [matiereId],
    );
    final evaluations = await compter(
      db,
      'SELECT COUNT(*) FROM evaluation_note n '
      'JOIN evaluation e ON e.id = n.evaluation_id WHERE e.matiere_id = ?',
      [matiereId],
    );
    return mensuelles + evaluations;
  }

  /// Nombre d'évaluations créées pour une matière.
  Future<int> nbEvaluations(int matiereId) => compter(
        _db,
        'SELECT COUNT(*) FROM evaluation WHERE matiere_id = ?',
        [matiereId],
      );

  Future<MatiereClasse> ajouter({
    required int classeId,
    required String nom,
    required int coefficient,
    int bareme = 20,
    bool facultative = false,
    int? enseignantId,
  }) async {
    controle.exiger(Permission.classesGerer, 'ajouter une matière');
    final nomValide = _nomValide(nom);
    _verifierCoefficient(coefficient);
    _verifierBareme(bareme);
    final matiere = await _db.transaction<MatiereClasse>((txn) async {
      await _verifierClasse(txn, classeId);
      await _verifierNomLibre(txn, classeId, nomValide);
      await _verifierEnseignant(txn, enseignantId);
      final ordre = await _prochainOrdre(txn, classeId);
      final id = await txn.insert('matiere_classe', {
        'classe_id': classeId,
        'nom': nomValide,
        'coefficient': coefficient,
        'ordre': ordre,
        'bareme': bareme,
        'facultative': facultative ? 1 : 0,
        'enseignant_id': enseignantId,
      });
      return MatiereClasse(
        id: id,
        classeId: classeId,
        nom: nomValide,
        coefficient: coefficient,
        ordre: ordre,
        bareme: bareme,
        facultative: facultative,
        enseignantId: enseignantId,
      );
    });
    await controle.noter('creation', 'matiere', id: matiere.id, details: nomValide);
    return matiere;
  }

  /// Modifie le nom, le coefficient, le barème, le caractère facultatif et/ou
  /// l'enseignant. Les notes déjà saisies restent inchangées. Le barème ne peut
  /// plus changer dès qu'une note existe (elle serait mal interprétée).
  /// [retirerEnseignant] enlève l'enseignant actuel.
  ///
  /// Un changement de coefficient (ou du caractère facultatif) s'applique à
  /// partir du mois [aPartirDuMois] (numéro civil) : les mois d'avant gardent
  /// l'ancien coefficient, donc leurs moyennes, classements et bulletins ne
  /// changent pas. Sans [aPartirDuMois], il s'applique dès le premier mois qui
  /// n'a ni note ni évaluation pour la matière et n'est pas verrouillé (octobre
  /// si rien n'est noté). Un mois déjà noté ou verrouillé est refusé.
  Future<void> modifier(
    int id, {
    String? nom,
    int? coefficient,
    int? bareme,
    bool? facultative,
    int? enseignantId,
    bool retirerEnseignant = false,
    int? aPartirDuMois,
  }) async {
    controle.exiger(Permission.classesGerer, 'modifier une matière');
    final nomValide = nom == null ? null : _nomValide(nom);
    if (coefficient != null) _verifierCoefficient(coefficient);
    if (bareme != null) _verifierBareme(bareme);
    if (aPartirDuMois != null && !moisScolaires.contains(aPartirDuMois)) {
      throw const ErreurGesco('Mois invalide : choisissez un mois de l\'année scolaire.');
    }
    var modifiee = false;
    await _db.transaction<void>((txn) async {
      final lignes = await txn.query(
        'matiere_classe',
        where: 'id = ?',
        whereArgs: [id],
      );
      if (lignes.isEmpty) throw const ErreurGesco('Matière introuvable.');
      final classeId = lignes.first['classe_id'] as int;
      if (nomValide != null) {
        await _verifierNomLibre(txn, classeId, nomValide, sauf: id);
      }
      if (bareme != null && bareme != (lignes.first['bareme'] as int? ?? 20)) {
        final notes = await _nbNotes(txn, id);
        final evaluations = await compter(
          txn,
          'SELECT COUNT(*) FROM evaluation WHERE matiere_id = ?',
          [id],
        );
        if (notes > 0 || evaluations > 0) {
          throw ErreurGesco(
            'Le barème de « ${lignes.first['nom']} » ne peut plus changer : '
            '${notes > 0 ? pluriel(notes, 'note') : pluriel(evaluations, 'évaluation')} '
            '${(notes > 0 ? notes : evaluations) > 1 ? 'sont enregistrées' : 'est enregistrée'}.',
          );
        }
      }
      if (enseignantId != null) await _verifierEnseignant(txn, enseignantId);
      final valeurs = <String, Object?>{
        if (nomValide != null) 'nom': nomValide,
        if (bareme != null) 'bareme': bareme,
      };
      if (enseignantId != null) {
        valeurs['enseignant_id'] = enseignantId;
      } else if (retirerEnseignant) {
        valeurs['enseignant_id'] = null;
      }
      // Coefficient et caractère facultatif : valeur par mois (historique).
      final coefActuel = lignes.first['coefficient'] as int;
      final facActuelle = ((lignes.first['facultative'] as int?) ?? 0) == 1;
      final coefNouveau = coefficient ?? coefActuel;
      final facNouvelle = facultative ?? facActuelle;
      final valeurChange = coefNouveau != coefActuel || facNouvelle != facActuelle;
      if (valeurs.isEmpty && !valeurChange) return;
      if (valeurChange) {
        final libre = await HistoriqueCoefficients.premierRangLibre(txn, id);
        await HistoriqueCoefficients.appliquer(
          txn,
          id,
          coefficient: coefNouveau,
          facultative: facNouvelle,
          rangDebut: aPartirDuMois == null ? libre : rangDuMois(aPartirDuMois),
          nomMatiere: nomValide ?? lignes.first['nom'] as String,
        );
      }
      if (valeurs.isNotEmpty) {
        await txn.update(
          'matiere_classe',
          valeurs,
          where: 'id = ?',
          whereArgs: [id],
        );
      }
      modifiee = true;
    });
    if (modifiee) {
      await controle.noter(
        'modification',
        'matiere',
        id: id,
        details: [
          if (nomValide != null) nomValide,
          if (coefficient != null) 'coefficient $coefficient',
          if (bareme != null) 'barème $bareme',
          if (facultative != null) facultative ? 'facultative' : 'obligatoire',
          if (enseignantId != null) 'enseignant n° $enseignantId',
          if (retirerEnseignant && enseignantId == null) 'sans enseignant',
        ].join(', '),
      );
    }
  }

  /// Archive ([archivee] vrai) ou restaure (faux) une matière à partir du mois
  /// [aPartirDuMois] (numéro civil). Une matière archivée n'est plus attendue à
  /// partir de ce mois : plus de saisie, plus de moyenne, plus de mois
  /// « incomplet ». Les mois d'avant gardent la matière, avec ses notes : leurs
  /// moyennes, classements et bulletins ne changent pas, et elle reste visible
  /// dans les bulletins de ces mois. Sans [aPartirDuMois], l'archivage commence
  /// au premier mois sans note ni évaluation pour la matière et non verrouillé.
  /// Un mois déjà noté ou verrouillé est refusé. Aucune note n'est supprimée.
  Future<void> archiver(int id, {bool archivee = true, int? aPartirDuMois}) async {
    controle.exiger(
      Permission.classesGerer,
      archivee ? 'archiver une matière' : 'restaurer une matière',
    );
    if (aPartirDuMois != null && !moisScolaires.contains(aPartirDuMois)) {
      throw const ErreurGesco('Mois invalide : choisissez un mois de l\'année scolaire.');
    }
    late String nom;
    await _db.transaction<void>((txn) async {
      final lignes = await txn.query('matiere_classe', where: 'id = ?', whereArgs: [id]);
      if (lignes.isEmpty) throw const ErreurGesco('Matière introuvable.');
      nom = lignes.first['nom'] as String;
      final libre = await HistoriqueCoefficients.premierRangLibre(txn, id);
      await HistoriqueCoefficients.appliquerArchivage(
        txn,
        id,
        archivee: archivee,
        rangDebut: aPartirDuMois == null ? libre : rangDuMois(aPartirDuMois),
        nomMatiere: nom,
      );
    });
    await controle.noter(
      archivee ? 'archivage' : 'restauration',
      'matiere',
      id: id,
      details: nom,
    );
  }

  /// Supprime une matière. Refusé si des notes y sont rattachées : on ne perd
  /// jamais de notes par accident.
  Future<void> supprimer(int id) async {
    controle.exiger(Permission.classesGerer, 'supprimer une matière');
    final lignes = await _db.query(
      'matiere_classe',
      where: 'id = ?',
      whereArgs: [id],
    );
    if (lignes.isEmpty) throw const ErreurGesco('Matière introuvable.');
    final nom = lignes.first['nom'] as String;
    final notes = await nbNotes(id);
    if (notes > 0) {
      throw ErreurGesco(
        'Impossible de supprimer la matière « $nom » : '
        '${pluriel(notes, 'note')} y '
        '${notes > 1 ? 'sont enregistrées' : 'est enregistrée'}.',
      );
    }
    final evaluations = await nbEvaluations(id);
    if (evaluations > 0) {
      throw ErreurGesco(
        'Impossible de supprimer la matière « $nom » : '
        '${pluriel(evaluations, 'évaluation')} y '
        '${evaluations > 1 ? 'sont rattachées' : 'est rattachée'}. '
        'Supprimez-les d\'abord.',
      );
    }
    await _db.delete('matiere_classe', where: 'id = ?', whereArgs: [id]);
    await controle.noter('suppression', 'matiere', id: id, details: nom);
  }

  /// Définit l'ordre d'affichage. [idsDansLOrdre] doit contenir exactement
  /// les matières de la classe, chacune une fois.
  Future<void> reordonner(int classeId, List<int> idsDansLOrdre) async {
    controle.exiger(Permission.classesGerer, 'réordonner les matières');
    await _db.transaction<void>((txn) async {
      final actuelles = await txn.query(
        'matiere_classe',
        columns: ['id'],
        where: 'classe_id = ?',
        whereArgs: [classeId],
      );
      final idsActuels = {for (final l in actuelles) l['id'] as int};
      final idsDemandes = idsDansLOrdre.toSet();
      if (idsDemandes.length != idsDansLOrdre.length ||
          idsDemandes.length != idsActuels.length ||
          !idsActuels.containsAll(idsDemandes)) {
        throw const ErreurGesco(
          'L\'ordre demandé ne correspond pas aux matières de la classe.',
        );
      }
      for (var i = 0; i < idsDansLOrdre.length; i++) {
        await txn.update(
          'matiere_classe',
          {'ordre': i},
          where: 'id = ?',
          whereArgs: [idsDansLOrdre[i]],
        );
      }
    });
  }

  /// Copie dans [versClasseId] les matières de [depuisClasseId] qui n'y
  /// existent pas encore (comparaison du nom sans tenir compte de la casse,
  /// archivées comprises). Les matières archivées de la source ne sont pas
  /// copiées. Retourne le nombre de matières ajoutées.
  Future<int> copier({
    required int depuisClasseId,
    required int versClasseId,
  }) async {
    controle.exiger(Permission.classesGerer, 'copier des matières');
    if (depuisClasseId == versClasseId) {
      throw const ErreurGesco(
        'Choisissez une classe différente comme source de la copie.',
      );
    }
    final ajoutees = await _db.transaction<int>((txn) async {
      await _verifierClasse(txn, depuisClasseId);
      await _verifierClasse(txn, versClasseId);
      final sources = await txn.query(
        'matiere_classe',
        where: 'classe_id = ?',
        whereArgs: [depuisClasseId],
        orderBy: 'ordre, id',
      );
      final presentes = {
        for (final l in await txn.query(
          'matiere_classe',
          columns: ['nom'],
          where: 'classe_id = ?',
          whereArgs: [versClasseId],
        ))
          (l['nom'] as String).toLowerCase(),
      };
      var ordre = await _prochainOrdre(txn, versClasseId);
      var copiees = 0;
      for (final s in sources) {
        final nom = s['nom'] as String;
        if (((s['archivee'] as int?) ?? 0) == 1) continue;
        if (presentes.contains(nom.toLowerCase())) continue;
        await txn.insert('matiere_classe', {
          'classe_id': versClasseId,
          'nom': nom,
          'coefficient': s['coefficient'],
          'ordre': ordre++,
          'bareme': s['bareme'],
          'facultative': s['facultative'],
        });
        copiees++;
      }
      return copiees;
    });
    if (ajoutees > 0) {
      await controle.noter(
        'copie',
        'matiere',
        id: versClasseId,
        details: '$ajoutees matière(s) copiée(s)',
      );
    }
    return ajoutees;
  }

  static String _nomValide(String nom) {
    final n = nom.trim();
    if (n.isEmpty) {
      throw const ErreurGesco('Le nom de la matière est obligatoire.');
    }
    if (n.length > 80) {
      throw const ErreurGesco('Le nom de la matière est trop long (80 caractères maximum).');
    }
    return n;
  }

  static void _verifierCoefficient(int coefficient) {
    if (coefficient <= 0 || coefficient > coefficientMax) {
      throw const ErreurGesco(
        'Le coefficient doit être strictement positif et inférieur à 100.',
      );
    }
  }

  static void _verifierBareme(int bareme) {
    if (bareme < 1 || bareme > 1000) {
      throw const ErreurGesco('Le barème doit être compris entre 1 et 1000.');
    }
  }

  static Future<void> _verifierEnseignant(DatabaseExecutor db, int? id) async {
    if (id == null) return;
    final ok = await compter(db, 'SELECT COUNT(*) FROM enseignant WHERE id = ?', [id]);
    if (ok == 0) throw const ErreurGesco('Enseignant introuvable.');
  }

  static Future<void> _verifierClasse(DatabaseExecutor db, int classeId) async {
    final existe = await compter(
      db,
      'SELECT COUNT(*) FROM classe WHERE id = ?',
      [classeId],
    );
    if (existe == 0) throw const ErreurGesco('Classe introuvable.');
  }

  static Future<void> _verifierNomLibre(
    DatabaseExecutor db,
    int classeId,
    String nom, {
    int? sauf,
  }) async {
    // Comparaison faite en Dart : la fonction lower() de SQLite ne gère pas
    // les lettres accentuées (« Éducation » et « éducation » seraient
    // considérées comme différentes).
    final existantes = await db.query(
      'matiere_classe',
      columns: ['id', 'nom'],
      where: 'classe_id = ?',
      whereArgs: [classeId],
    );
    final cible = nom.toLowerCase();
    for (final l in existantes) {
      if (l['id'] != sauf && (l['nom'] as String).toLowerCase() == cible) {
        throw ErreurGesco('La matière « $nom » existe déjà dans cette classe.');
      }
    }
  }

  static Future<int> _prochainOrdre(DatabaseExecutor db, int classeId) async {
    final lignes = await db.rawQuery(
      'SELECT COALESCE(MAX(ordre), -1) + 1 FROM matiere_classe '
      'WHERE classe_id = ?',
      [classeId],
    );
    return (lignes.first.values.first as int?) ?? 0;
  }
}
