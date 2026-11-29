import 'dart:typed_data';

import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../domain/permissions.dart';
import '../controle.dart';
import '../erreurs.dart';
import '../images.dart';
import '../modeles_donnees.dart';

/// Lecture et enregistrement de la fiche de l'établissement (nom, adresse,
/// coordonnées, logo). Le logo est conservé dans la base : il suit les
/// sauvegardes et apparaît sur tous les documents imprimables.
class EtablissementDepot {
  EtablissementDepot(this._db, {this.controle = Controle.aucun});

  final Database _db;
  final Controle controle;

  Future<Etablissement> lire() async {
    final lignes = await _db.query('etablissement', where: 'id = 1');
    if (lignes.isEmpty) return const Etablissement();
    final l = lignes.first;
    return Etablissement(
      nom: (l['nom'] as String?) ?? '',
      adresse: (l['adresse'] as String?) ?? '',
      telephone: (l['telephone'] as String?) ?? '',
      email: (l['email'] as String?) ?? '',
      logo: l['logo'] as Uint8List?,
      directeur: (l['directeur'] as String?) ?? '',
      devise: (l['devise'] as String?) ?? '',
      infosAdmin: (l['infos_admin'] as String?) ?? '',
      signatureDirecteur: l['signature_directeur'] as Uint8List?,
      cachet: l['cachet'] as Uint8List?,
      ministere: (l['ministere'] as String?) ?? '',
      ire: (l['ire'] as String?) ?? '',
      depDce: (l['dep_dce'] as String?) ?? '',
      ville: (l['ville'] as String?) ?? '',
      drapeau: l['drapeau'] as Uint8List?,
      titreSignataire: _ouDefaut(
        l['titre_signataire'] as String?,
        Etablissement.titreSignataireParDefaut,
      ),
      couleurTableau: _ouDefaut(
        l['couleur_tableau'] as String?,
        Etablissement.couleurTableauParDefaut,
      ),
    );
  }

  static String _ouDefaut(String? valeur, String defaut) =>
      (valeur == null || valeur.trim().isEmpty) ? defaut : valeur.trim();

  static const int longueurMaxDirecteur = 120;
  static const int longueurMaxDevise = 200;
  static const int longueurMaxInfos = 600;
  static const int longueurMaxEnteteBulletin = 80;

  /// Enregistre toute la fiche. Le logo est vérifié (PNG ou JPEG, 2 Mo max) ;
  /// un logo null supprime le logo existant.
  Future<void> enregistrer(Etablissement etablissement) async {
    controle.exiger(
      Permission.etablissementModifier,
      'modifier la fiche de l\'établissement',
    );
    final logo = etablissement.logo;
    if (logo != null) {
      verifierImage(logo, tailleMax: tailleMaxLogo, nom: 'Le logo');
    }
    final signature = etablissement.signatureDirecteur;
    if (signature != null) {
      verifierImage(signature, tailleMax: tailleMaxLogo, nom: 'La signature');
    }
    final cachet = etablissement.cachet;
    if (cachet != null) {
      verifierImage(cachet, tailleMax: tailleMaxLogo, nom: 'Le cachet');
    }
    final drapeau = etablissement.drapeau;
    if (drapeau != null) {
      verifierImage(drapeau, tailleMax: tailleMaxLogo, nom: 'Le drapeau');
    }
    final couleur = etablissement.couleurTableau.trim().isEmpty
        ? Etablissement.couleurTableauParDefaut
        : etablissement.couleurTableau.trim();
    if (!Etablissement.formeCouleur.hasMatch(couleur)) {
      throw const ErreurGesco(
        'La couleur du tableau doit s\'écrire # suivi de six chiffres ou lettres '
        'de A à F, par exemple #C2258F.',
      );
    }
    void longueur(String valeur, int max, String nom) {
      if (valeur.trim().length > max) {
        throw ErreurGesco('$nom est trop long ($max caractères au maximum).');
      }
    }

    longueur(etablissement.directeur, longueurMaxDirecteur, 'Le nom du directeur');
    longueur(etablissement.devise, longueurMaxDevise, 'La devise');
    longueur(etablissement.infosAdmin, longueurMaxInfos, 'Les informations administratives');
    longueur(etablissement.ministere, longueurMaxEnteteBulletin, 'Le code du ministère');
    longueur(etablissement.ire, longueurMaxEnteteBulletin, 'L\'inspection régionale (IRE)');
    longueur(etablissement.depDce, longueurMaxEnteteBulletin, 'La direction (DEP/DCE)');
    longueur(etablissement.ville, longueurMaxEnteteBulletin, 'La ville');
    longueur(etablissement.titreSignataire, longueurMaxEnteteBulletin, 'Le titre du signataire');
    await _db.insert(
      'etablissement',
      {
        'id': 1,
        'nom': etablissement.nom.trim(),
        'adresse': etablissement.adresse.trim(),
        'telephone': etablissement.telephone.trim(),
        'email': etablissement.email.trim(),
        'logo': logo,
        'directeur': etablissement.directeur.trim(),
        'devise': etablissement.devise.trim(),
        'infos_admin': etablissement.infosAdmin.trim(),
        'signature_directeur': signature,
        'cachet': cachet,
        'ministere': etablissement.ministere.trim(),
        'ire': etablissement.ire.trim(),
        'dep_dce': etablissement.depDce.trim(),
        'ville': etablissement.ville.trim(),
        'drapeau': drapeau,
        'titre_signataire': etablissement.titreSignataire.trim().isEmpty
            ? Etablissement.titreSignataireParDefaut
            : etablissement.titreSignataire.trim(),
        'couleur_tableau': couleur.toUpperCase(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await controle.noter(
      'modification',
      'etablissement',
      id: 1,
      details: etablissement.nom.trim(),
    );
  }
}
