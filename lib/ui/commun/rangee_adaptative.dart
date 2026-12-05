import 'package:flutter/widgets.dart';

import 'taille_ecran.dart';

/// Éléments côte à côte : à la ligne (comme un [Wrap]) sur tablette et
/// ordinateur ; sur téléphone, une seule ligne qui défile horizontalement, pour
/// ne pas manger la hauteur de l'écran (les en-têtes de page ne doivent pas
/// repousser le tableau hors de vue).
class RangeeAdaptative extends StatelessWidget {
  const RangeeAdaptative({
    super.key,
    required this.children,
    this.espace = 16,
    this.espaceLignes = 8,
  });

  final List<Widget> children;

  /// Espace horizontal entre deux éléments.
  final double espace;

  /// Espace vertical entre deux lignes (hors téléphone).
  final double espaceLignes;

  @override
  Widget build(BuildContext context) {
    if (!TailleEcran.de(context).estTelephone) {
      return Wrap(
        spacing: espace,
        runSpacing: espaceLignes,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: children,
      );
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) SizedBox(width: espace),
            children[i],
          ],
        ],
      ),
    );
  }
}
