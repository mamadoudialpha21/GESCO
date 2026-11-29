import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../app/etat_app.dart';
import '../../data/modeles_donnees.dart';
import '../../domain/permissions.dart';
import '../commun/composants.dart';
import '../commun/dialogues.dart';
import '../commun/selecteur_image.dart';
import '../theme.dart';

/// Nom, logo, adresse et coordonnées de l'établissement. Le logo apparaîtra
/// automatiquement sur tous les documents imprimables.
class OngletEtablissement extends StatefulWidget {
  const OngletEtablissement({super.key, required this.etat});

  final EtatApp etat;

  @override
  State<OngletEtablissement> createState() => _OngletEtablissementState();
}

class _OngletEtablissementState extends State<OngletEtablissement> {
  late final TextEditingController _nom;
  late final TextEditingController _adresse;
  late final TextEditingController _telephone;
  late final TextEditingController _email;
  late final TextEditingController _directeur;
  late final TextEditingController _devise;
  late final TextEditingController _infosAdmin;
  late final TextEditingController _ministere;
  late final TextEditingController _ire;
  late final TextEditingController _depDce;
  late final TextEditingController _ville;
  late final TextEditingController _titreSignataire;
  late final TextEditingController _couleur;
  Uint8List? _logo;
  Uint8List? _signature;
  Uint8List? _cachet;
  Uint8List? _drapeau;

  /// Couleurs proposées pour l'en-tête du tableau des bulletins.
  static const List<(String, String)> _couleursProposees = [
    ('Magenta', '#C2258F'),
    ('Bleu marine', '#1F3A68'),
    ('Vert', '#007A4D'),
    ('Rouge', '#B3202A'),
    ('Violet', '#5B2A86'),
    ('Anthracite', '#2B2F36'),
  ];

  @override
  void initState() {
    super.initState();
    final e = widget.etat.etablissement;
    _nom = TextEditingController(text: e.nom);
    _adresse = TextEditingController(text: e.adresse);
    _telephone = TextEditingController(text: e.telephone);
    _email = TextEditingController(text: e.email);
    _directeur = TextEditingController(text: e.directeur);
    _devise = TextEditingController(text: e.devise);
    _infosAdmin = TextEditingController(text: e.infosAdmin);
    _ministere = TextEditingController(text: e.ministere);
    _ire = TextEditingController(text: e.ire);
    _depDce = TextEditingController(text: e.depDce);
    _ville = TextEditingController(text: e.ville);
    _titreSignataire = TextEditingController(text: e.titreSignataire);
    _couleur = TextEditingController(text: e.couleurTableau);
    _logo = e.logo;
    _signature = e.signatureDirecteur;
    _cachet = e.cachet;
    _drapeau = e.drapeau;
  }

  @override
  void dispose() {
    _nom.dispose();
    _adresse.dispose();
    _telephone.dispose();
    _email.dispose();
    _directeur.dispose();
    _devise.dispose();
    _infosAdmin.dispose();
    _ministere.dispose();
    _ire.dispose();
    _depDce.dispose();
    _ville.dispose();
    _titreSignataire.dispose();
    _couleur.dispose();
    super.dispose();
  }

  Future<Uint8List?> _choisirImage(String nom) => choisirImage(context, nom);

  Future<void> _choisirLogo() async {
    final image = await _choisirImage('Le logo');
    if (image != null) setState(() => _logo = image);
  }

  Future<void> _choisirSignature() async {
    final image = await _choisirImage('La signature');
    if (image != null) setState(() => _signature = image);
  }

  Future<void> _choisirCachet() async {
    final image = await _choisirImage('Le cachet');
    if (image != null) setState(() => _cachet = image);
  }

  Future<void> _choisirDrapeau() async {
    final image = await _choisirImage('Le drapeau');
    if (image != null) setState(() => _drapeau = image);
  }

  /// Couleur écrite dans le champ, ou null si l'écriture n'est pas valide.
  Color? get _couleurSaisie {
    final texte = _couleur.text.trim();
    if (!Etablissement.formeCouleur.hasMatch(texte)) return null;
    return Color(0xFF000000 | int.parse(texte.substring(1), radix: 16));
  }

  Future<void> _enregistrer() async {
    final etat = widget.etat;
    final ok = await executer(
      context,
      () => etat.services.etablissements.enregistrer(
        Etablissement(
          nom: _nom.text,
          adresse: _adresse.text,
          telephone: _telephone.text,
          email: _email.text,
          logo: _logo,
          directeur: _directeur.text,
          devise: _devise.text,
          infosAdmin: _infosAdmin.text,
          signatureDirecteur: _signature,
          cachet: _cachet,
          ministere: _ministere.text,
          ire: _ire.text,
          depDce: _depDce.text,
          ville: _ville.text,
          drapeau: _drapeau,
          titreSignataire: _titreSignataire.text,
          couleurTableau: _couleur.text,
        ),
      ),
      succes: 'Informations de l\'établissement enregistrées.',
    );
    if (ok) await etat.charger();
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const TitreSection(
          'Établissement',
          sousTitre:
              'Ces informations figurent en en-tête des bulletins et des documents imprimés ; la signature et le cachet apparaissent en bas des bulletins.',
        ),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Carte(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: _nom,
                      decoration: champ('Nom de l\'établissement'),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _adresse,
                      decoration: champ('Adresse'),
                      maxLines: 2,
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _telephone,
                            decoration: champ('Téléphone'),
                            keyboardType: TextInputType.phone,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: TextField(
                            controller: _email,
                            decoration: champ('E-mail'),
                            keyboardType: TextInputType.emailAddress,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _directeur,
                      decoration: champ('Directeur ou directrice'),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _devise,
                      decoration: champ('Devise'),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _infosAdmin,
                      decoration: champ(
                        'Informations administratives',
                        aide: 'Agrément, boîte postale, ville... (imprimé dans l\'en-tête)',
                      ),
                      maxLines: 3,
                    ),
                    const SizedBox(height: 24),
                    SelecteurImage(
                      titre: 'Logo',
                      image: _logo,
                      onChoisir: _choisirLogo,
                      onRetirer: () => setState(() => _logo = null),
                    ),
                    const SizedBox(height: 20),
                    SelecteurImage(
                      titre: 'Signature du directeur',
                      image: _signature,
                      onChoisir: _choisirSignature,
                      onRetirer: () => setState(() => _signature = null),
                    ),
                    const SizedBox(height: 20),
                    SelecteurImage(
                      titre: 'Cachet de l\'établissement',
                      image: _cachet,
                      onChoisir: _choisirCachet,
                      onRetirer: () => setState(() => _cachet = null),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      'Bulletin « Modèle Guinée »',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Ces informations sont imprimées en en-tête et en pied du bulletin. '
                      'Une ligne laissée vide n\'est pas imprimée.',
                      style: TextStyle(color: CouleursGesco.gris),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      key: const Key('etab_ministere'),
                      controller: _ministere,
                      decoration: champ('Code du ministère', aide: 'Par exemple MEPU-A'),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            key: const Key('etab_ire'),
                            controller: _ire,
                            decoration: champ(
                              'IRE (inspection régionale)',
                              aide: 'Imprimé « IRE : ... »',
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: TextField(
                            key: const Key('etab_dep_dce'),
                            controller: _depDce,
                            decoration: champ(
                              'DEP/DCE (direction)',
                              aide: 'Imprimé « DEP/DCE : ... »',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            key: const Key('etab_ville'),
                            controller: _ville,
                            decoration: champ(
                              'Ville',
                              aide: 'Imprimée devant la date : « CONAKRY, le ... »',
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: TextField(
                            key: const Key('etab_titre_signataire'),
                            controller: _titreSignataire,
                            decoration: champ(
                              'Titre du signataire',
                              aide: 'Imprimé au-dessus de la signature',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: TextField(
                            key: const Key('etab_couleur'),
                            controller: _couleur,
                            onChanged: (_) => setState(() {}),
                            decoration: champ(
                              'Couleur de l\'en-tête du tableau',
                              aide: 'Au format #RRGGBB, par exemple #C2258F',
                              erreur: _couleurSaisie == null ? 'Couleur non valide' : null,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Container(
                          key: const Key('etab_couleur_apercu'),
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: _couleurSaisie ?? Colors.white,
                            border: Border.all(color: CouleursGesco.bordureChamp),
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        for (final (nom, code) in _couleursProposees)
                          ActionChip(
                            key: Key('etab_couleur_$code'),
                            avatar: CircleAvatar(
                              backgroundColor:
                                  Color(0xFF000000 | int.parse(code.substring(1), radix: 16)),
                            ),
                            label: Text(nom),
                            onPressed: () => setState(() => _couleur.text = code),
                          ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    SelecteurImage(
                      titre: 'Drapeau (le drapeau de la Guinée est utilisé tant qu\'aucune image n\'est choisie)',
                      image: _drapeau,
                      onChoisir: _choisirDrapeau,
                      onRetirer: () => setState(() => _drapeau = null),
                    ),
                    const SizedBox(height: 24),
                    FilledButton.icon(
                      onPressed:
                          widget.etat.peut(Permission.etablissementModifier)
                              ? _enregistrer
                              : null,
                      icon: const Icon(Icons.save),
                      label: const Text('Enregistrer'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
