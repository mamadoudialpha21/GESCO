import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/acces.dart';
import '../../data/erreurs.dart';
import '../../data/modeles_securite.dart';
import '../commun/composants.dart';
import '../theme.dart';
import 'cadre_acces.dart';

/// Premier démarrage : deux choix. « Créer un administrateur » (comptes avec
/// mot de passe, rôles et journal par personne) ou « Utiliser sans compte »
/// (GESCO s'ouvre directement ; un administrateur pourra être créé plus tard
/// depuis la page Sécurité).
class EcranPremierDemarrage extends StatefulWidget {
  const EcranPremierDemarrage({super.key, required this.acces});

  final Acces acces;

  @override
  State<EcranPremierDemarrage> createState() => _EcranPremierDemarrageState();
}

class _EcranPremierDemarrageState extends State<EcranPremierDemarrage> {
  bool _creation = false;
  bool _enCours = false;
  String? _erreur;

  Future<void> _utiliserSansCompte() async {
    final oui = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Utiliser GESCO sans compte ?'),
        content: const Text(
          'GESCO s\'ouvrira directement, sans identifiant ni mot de passe. Toute '
          'personne qui ouvre GESCO sur cet ordinateur pourra voir et modifier '
          'toutes les données : élèves, notes, bulletins, sauvegardes.\n\n'
          'Vous pourrez créer un administrateur plus tard, depuis la page Sécurité : '
          'vos données seront conservées.',
        ),
        actions: [
          TextButton(
            key: const Key('sans_compte_annuler'),
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            key: const Key('sans_compte_confirmer'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Utiliser sans compte'),
          ),
        ],
      ),
    );
    if (oui != true || !mounted || _enCours) return;
    setState(() {
      _enCours = true;
      _erreur = null;
    });
    try {
      await widget.acces.utiliserSansCompte();
    } on ErreurGesco catch (e) {
      if (mounted) setState(() => _erreur = e.message);
    } catch (e) {
      if (mounted) setState(() => _erreur = 'Erreur inattendue : $e');
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_creation) {
      return CreationAdministrateur(
        creer: widget.acces.creerPremierAdministrateur,
        terminer: widget.acces.demarrer,
        retour: () => setState(() => _creation = false),
      );
    }
    return CadreAcces(
      titre: 'Bienvenue dans GESCO',
      sousTitre: 'Comment voulez-vous utiliser GESCO sur cet ordinateur ?',
      largeurMax: 520,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Choix(
            cle: const Key('choix_creer_admin'),
            icone: Icons.admin_panel_settings_outlined,
            titre: 'Créer un administrateur',
            texte: 'Chaque personne a son compte et son mot de passe ; le journal '
                'indique qui a fait quoi. Recommandé si plusieurs personnes '
                'utilisent l\'ordinateur.',
            onTap: _enCours ? null : () => setState(() => _creation = true),
          ),
          const SizedBox(height: 12),
          _Choix(
            cle: const Key('choix_sans_compte'),
            icone: Icons.lock_open_outlined,
            titre: 'Utiliser sans compte',
            texte: 'GESCO s\'ouvre directement, sans mot de passe. Pour un ordinateur '
                'utilisé par une seule personne. Vous pourrez créer un administrateur '
                'plus tard.',
            onTap: _enCours ? null : _utiliserSansCompte,
          ),
          if (_erreur != null) ...[
            const SizedBox(height: 12),
            MessageErreur(_erreur!),
          ],
        ],
      ),
    );
  }
}

class _Choix extends StatelessWidget {
  const _Choix({
    required this.cle,
    required this.icone,
    required this.titre,
    required this.texte,
    required this.onTap,
  });

  final Key cle;
  final IconData icone;
  final String titre;
  final String texte;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Carte(
      child: InkWell(
        key: cle,
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icone, color: CouleursGesco.bleu, size: 28),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titre,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                    ),
                    const SizedBox(height: 4),
                    Text(texte, style: const TextStyle(color: CouleursGesco.gris)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.chevron_right, color: CouleursGesco.gris),
            ],
          ),
        ),
      ),
    );
  }
}

/// Crée l'administrateur d'une installation puis affiche, une seule fois, le
/// code de récupération. Sert au premier démarrage et à l'activation des comptes
/// depuis le mode sans compte.
class CreationAdministrateur extends StatefulWidget {
  const CreationAdministrateur({
    super.key,
    required this.creer,
    required this.terminer,
    this.retour,
  });

  /// Crée le compte et retourne le code de récupération.
  final Future<({Utilisateur utilisateur, String codeRecuperation})> Function({
    required String identifiant,
    required String nomComplet,
    required String motDePasse,
  }) creer;

  /// Appelée quand le code a été noté : ouvre la session de l'administrateur.
  final Future<void> Function(Utilisateur administrateur) terminer;

  /// Retour au choix précédent (absent une fois le compte créé).
  final VoidCallback? retour;

  @override
  State<CreationAdministrateur> createState() => _CreationAdministrateurState();
}

class _CreationAdministrateurState extends State<CreationAdministrateur> {
  final _nom = TextEditingController();
  final _identifiant = TextEditingController(text: 'admin');
  final _motDePasse = TextEditingController();
  final _confirmation = TextEditingController();
  String? _erreur;
  bool _enCours = false;

  Utilisateur? _cree;
  String? _code;
  bool _note = false;

  @override
  void dispose() {
    _nom.dispose();
    _identifiant.dispose();
    _motDePasse.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _creer() async {
    if (_enCours) return;
    if (_motDePasse.text != _confirmation.text) {
      setState(() => _erreur = 'Les deux mots de passe ne sont pas identiques.');
      return;
    }
    setState(() {
      _enCours = true;
      _erreur = null;
    });
    try {
      final r = await widget.creer(
        identifiant: _identifiant.text,
        nomComplet: _nom.text,
        motDePasse: _motDePasse.text,
      );
      if (mounted) {
        setState(() {
          _cree = r.utilisateur;
          _code = r.codeRecuperation;
        });
      }
    } on ErreurGesco catch (e) {
      if (mounted) setState(() => _erreur = e.message);
    } catch (e) {
      if (mounted) setState(() => _erreur = 'Erreur inattendue : $e');
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  Future<void> _terminer() async {
    if (_enCours) return;
    setState(() {
      _enCours = true;
      _erreur = null;
    });
    try {
      await widget.terminer(_cree!);
    } on ErreurGesco catch (e) {
      if (mounted) setState(() => _erreur = e.message);
    } catch (e) {
      if (mounted) setState(() => _erreur = 'Erreur inattendue : $e');
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Une fois le compte créé, on ne quitte plus l'écran avant d'avoir noté le
    // code : il ne sera plus affiché.
    return PopScope(
      canPop: _code == null,
      child: _code != null && _cree != null ? _ecranCode(context) : _formulaire(context),
    );
  }

  Widget _formulaire(BuildContext context) {
    return CadreAcces(
      titre: 'Créer le compte administrateur',
      sousTitre: 'Il pourra ensuite créer les comptes de la direction et des '
          'enseignants.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('premier_nom'),
            controller: _nom,
            decoration: champ('Nom complet (facultatif)'),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('premier_identifiant'),
            controller: _identifiant,
            autocorrect: false,
            decoration: champ(
              'Identifiant',
              aide: 'Lettres, chiffres, point, tiret (3 caractères minimum)',
            ),
          ),
          const SizedBox(height: 12),
          ChampMotDePasse(
            key: const Key('premier_mot_de_passe'),
            controleur: _motDePasse,
            libelle: 'Mot de passe',
            aide: '6 caractères minimum',
          ),
          const SizedBox(height: 12),
          ChampMotDePasse(
            key: const Key('premier_confirmation'),
            controleur: _confirmation,
            libelle: 'Confirmer le mot de passe',
            onSubmitted: _creer,
          ),
          if (_erreur != null) ...[
            const SizedBox(height: 12),
            MessageErreur(_erreur!),
          ],
          const SizedBox(height: 16),
          FilledButton(
            key: const Key('bouton_creer_admin'),
            onPressed: _enCours ? null : _creer,
            child: const Text('Créer le compte'),
          ),
          if (widget.retour != null) ...[
            const SizedBox(height: 8),
            TextButton(
              key: const Key('bouton_retour_choix'),
              onPressed: _enCours ? null : widget.retour,
              child: const Text('Retour'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _ecranCode(BuildContext context) {
    return CadreAcces(
      titre: 'Code de récupération',
      sousTitre: 'Si vous oubliez le mot de passe de l\'administrateur, ce code '
          'est le seul moyen de retrouver l\'accès sans perdre de données. '
          'Il ne sera plus affiché.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: CouleursGesco.bleuClair,
              borderRadius: BorderRadius.circular(10),
            ),
            child: SelectableText(
              _code!,
              key: const Key('code_recuperation'),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                letterSpacing: 2,
                color: CouleursGesco.texte,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: _code!));
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Code copié')),
                  );
                }
              },
              icon: const Icon(Icons.copy, size: 18),
              label: const Text('Copier'),
            ),
          ),
          CheckboxListTile(
            key: const Key('case_code_note'),
            value: _note,
            onChanged: (v) => setState(() => _note = v ?? false),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'J\'ai noté ce code et je le garde en lieu sûr.',
              style: TextStyle(fontSize: 14),
            ),
          ),
          if (_erreur != null) ...[
            const SizedBox(height: 8),
            MessageErreur(_erreur!),
          ],
          const SizedBox(height: 8),
          FilledButton(
            key: const Key('bouton_commencer'),
            onPressed: _note && !_enCours ? _terminer : null,
            child: const Text('Commencer'),
          ),
        ],
      ),
    );
  }
}
