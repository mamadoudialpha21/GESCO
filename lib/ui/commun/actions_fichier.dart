import 'package:flutter/material.dart';

import '../../platform/fichiers_systeme.dart';
import '../../platform/plateforme.dart';
import 'apercu_pdf.dart';
import 'dialogues.dart';

/// « Partager » : feuille de partage du système (WhatsApp, courriel, Drive...).
/// N'apparaît que sur téléphone et tablette ; ne prend aucune place ailleurs.
class BoutonPartager extends StatelessWidget {
  const BoutonPartager({super.key, required this.chemin, this.titre});

  final String chemin;
  final String? titre;

  @override
  Widget build(BuildContext context) {
    if (!Plateforme.courante.peutPartager) return const SizedBox.shrink();
    return OutlinedButton.icon(
      onPressed: () async {
        final ok = await FichiersSysteme.courant.partager(chemin, titre: titre);
        if (!ok && context.mounted) {
          afficherMessage(context, 'Impossible de partager le fichier.', erreur: true);
        }
      },
      icon: const Icon(Icons.share_outlined, size: 18),
      label: const Text('Partager'),
    );
  }
}

/// « Aperçu et impression » d'un PDF enregistré.
class BoutonApercuImpression extends StatelessWidget {
  const BoutonApercuImpression({super.key, required this.chemin, this.titre});

  final String chemin;
  final String? titre;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: () => PageApercuPdf.ouvrir(context, chemin: chemin, titre: titre),
      icon: const Icon(Icons.print_outlined, size: 18),
      label: const Text('Aperçu et impression'),
    );
  }
}
