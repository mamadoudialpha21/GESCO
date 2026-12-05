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
///
/// Le [Scaffold] retire la hauteur du clavier du MediaQuery de son contenu :
/// l'information est donc lue au-dessus de lui, par [FournisseurClavier], et
/// transmise par [EtatClavier]. Sans fournisseur (page affichée seule), on lit
/// le MediaQuery.
bool clavierAffiche(BuildContext context) => EtatClavier.de(context);

/// Indique aux pages si le clavier à l'écran est affiché.
class EtatClavier extends InheritedWidget {
  const EtatClavier({super.key, required this.affiche, required super.child});

  final bool affiche;

  static bool de(BuildContext context) {
    final etat = context.dependOnInheritedWidgetOfExactType<EtatClavier>();
    return etat?.affiche ?? MediaQuery.viewInsetsOf(context).bottom > 0;
  }

  @override
  bool updateShouldNotify(EtatClavier ancien) => ancien.affiche != affiche;
}

/// À placer au-dessus du [Scaffold] : lit la hauteur du clavier et la transmet
/// à tout le contenu. Seule la lecture du MediaQuery se refait quand le clavier
/// bouge ; [child] (le même objet) n'est reconstruit que si le clavier passe de
/// caché à affiché ou l'inverse.
class FournisseurClavier extends StatelessWidget {
  const FournisseurClavier({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => EtatClavier(
        affiche: MediaQuery.viewInsetsOf(context).bottom > 0,
        child: child,
      );
}
