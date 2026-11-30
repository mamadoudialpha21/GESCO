import 'package:flutter/material.dart';

import '../../domain/periodes.dart';
import 'composants.dart';

/// Choix du mois à partir duquel un nouveau coefficient s'applique.
///
/// Les mois déjà notés ou verrouillés ne sont pas proposés : ils gardent
/// l'ancien coefficient, donc leurs moyennes, classements et bulletins ne
/// changent pas. [valeur] null = « dès que possible » (le premier mois libre).
class ChoixMoisCoefficient extends StatelessWidget {
  const ChoixMoisCoefficient({
    super.key,
    required this.mois,
    required this.valeur,
    required this.onChanged,
    required this.libelleAuto,
    this.aide,
  });

  /// Mois proposés (numéros civils), dans l'ordre de l'année scolaire.
  final List<int> mois;

  /// Mois choisi, ou null pour « dès que possible ».
  final int? valeur;
  final ValueChanged<int?> onChanged;

  /// Texte du choix « dès que possible ».
  final String libelleAuto;
  final String? aide;

  @override
  Widget build(BuildContext context) {
    return InputDecorator(
      decoration: champ('Appliquer le nouveau coefficient à partir de', aide: aide),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int?>(
          key: const Key('coefficient_a_partir_du_mois'),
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
