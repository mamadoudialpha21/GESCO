import 'package:flutter/widgets.dart';

/// Largeur à partir de laquelle l'écran est celui d'une tablette.
const double seuilTablette = 600;

/// Largeur à partir de laquelle l'écran est celui d'un ordinateur.
const double seuilOrdinateur = 1024;

/// Catégorie d'écran, d'après la largeur disponible (pas le type d'appareil :
/// un ordinateur dont la fenêtre est étroite reçoit la disposition téléphone).
enum TailleEcran {
  /// Moins de 600 px : barre de navigation en bas.
  telephone,

  /// 600 à 1023 px : menu réduit sur le côté (icônes et noms courts).
  tablette,

  /// 1024 px et plus : menu latéral complet.
  ordinateur;

  static TailleEcran pour(double largeur) {
    if (largeur < seuilTablette) return TailleEcran.telephone;
    if (largeur < seuilOrdinateur) return TailleEcran.tablette;
    return TailleEcran.ordinateur;
  }

  static TailleEcran de(BuildContext context) =>
      pour(MediaQuery.sizeOf(context).width);

  bool get estTelephone => this == TailleEcran.telephone;
}

/// Vrai quand le clavier à l'écran est affiché : la hauteur disponible est
/// alors réduite, les pages à tableau libèrent la place en masquant leurs
/// en-têtes (ils reviennent quand le clavier se ferme).
bool clavierAffiche(BuildContext context) =>
    MediaQuery.viewInsetsOf(context).bottom > 0;
