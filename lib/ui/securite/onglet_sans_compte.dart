import 'package:flutter/material.dart';

import '../../app/etat_app.dart';
import '../acces/ecran_premier_demarrage.dart';
import '../commun/composants.dart';
import '../theme.dart';

/// Onglet « Accès » de la page Sécurité, visible quand GESCO s'utilise sans
/// compte : explique ce que cela implique et permet de créer l'administrateur
/// (les données sont conservées).
class OngletSansCompte extends StatelessWidget {
  const OngletSansCompte({super.key, required this.etat});

  final EtatApp etat;

  Future<void> _creerAdministrateur(BuildContext context) {
    final acces = etat.acces;
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (ctx) => CreationAdministrateur(
          creer: acces.activerLesComptes,
          terminer: (administrateur) async {
            await acces.terminerActivationDesComptes(administrateur);
            // La porte d'accès affiche déjà l'application connectée : on retire
            // l'écran de création posé par-dessus.
            if (ctx.mounted) Navigator.of(ctx).pop();
          },
          retour: () => Navigator.of(ctx).pop(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const TitreSection(
          'Accès',
          sousTitre: 'GESCO s\'utilise actuellement sans compte.',
        ),
        const SizedBox(height: 16),
        const Carte(
          key: Key('carte_sans_compte'),
          couleur: CouleursGesco.orangeClair,
          bordure: CouleursGesco.orange,
          padding: EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.lock_open, color: CouleursGesco.orange),
              SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Aucun identifiant ni mot de passe n\'est demandé. Toute personne '
                  'qui ouvre GESCO sur cet ordinateur peut voir et modifier toutes les '
                  'données (élèves, notes, bulletins) et en faire une copie. Le journal '
                  'et l\'historique des notes signent « Sans compte ».',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Carte(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Créer un administrateur',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
              ),
              const SizedBox(height: 6),
              const Text(
                'Vos élèves, vos notes et vos paramètres sont conservés. Ensuite, un '
                'identifiant et un mot de passe seront demandés à chaque ouverture ; '
                'l\'administrateur pourra créer les comptes de la direction et des '
                'enseignants, et le journal indiquera qui a fait quoi. Un code de '
                'récupération vous sera remis : il permet de retrouver l\'accès si le '
                'mot de passe est perdu. Notez-le et gardez-le en lieu sûr.',
                style: TextStyle(color: CouleursGesco.gris),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                key: const Key('sans_compte_activer'),
                onPressed: () => _creerAdministrateur(context),
                icon: const Icon(Icons.admin_panel_settings_outlined),
                label: const Text('Créer un administrateur…'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
