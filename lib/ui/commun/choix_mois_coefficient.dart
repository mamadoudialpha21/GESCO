import 'package:flutter/material.dart';

import '../../domain/periodes.dart';
import 'composants.dart';

/// Choix du mois à partir duquel un changement s'applique (nouveau coefficient,
/// archivage ou restauration d'une matière).
///
/// Les mois déjà notés ou verrouillés ne sont pas proposés : ils gardent
/// leur état, donc leurs moyennes, classements et bulletins ne changent pas.
/// [valeur] null = « dès que possible » (le premier mois libre).
class ChoixMoisCoefficient extends StatelessWidget {
  const ChoixMoisCoefficient({
    super.key,
    required this.mois,
    required this.valeur,
    required this.onChanged,
    required this.libelleAuto,
    this.aide,
    this.etiquette = 'Appliquer le nouveau coefficient à partir de',
    this.cle = const Key('coefficient_a_partir_du_mois'),
  });

  /// Mois proposés (numéros civils), dans l'ordre de l'année scolaire.
  final List<int> mois;

  /// Mois choisi, ou null pour « dès que possible ».
  final int? valeur;
  final ValueChanged<int?> onChanged;

  /// Texte du choix « dès que possible ».
  final String libelleAuto;
  final String? aide;

  /// Titre du champ.
  final String etiquette;

  /// Clé du menu déroulant (pour les tests).
  final Key cle;

  @override
  Widget build(BuildContext context) {
    return InputDecorator(
      decoration: champ(etiquette, aide: aide),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int?>(
          key: cle,
          isExpanded: true,
          isDense: true,
          value: mois.contains(valeur) ? valeur : null,
          items: [
            DropdownMenuItem<int?>(value: null, child: Text(libelleAuto)),
            for (final m in mois) DropdownMenuItem<int?>(value: m, child: Text(libelleMois(m))),
          ],
          onChanged: onChanged,
        ),
      ),
    );
  }
}
