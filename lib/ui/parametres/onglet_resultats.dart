import 'package:flutter/material.dart';

import '../../app/etat_app.dart';
import '../../domain/arrondi.dart';
import '../../domain/modeles.dart';
import '../commun/chargeur.dart';
import '../commun/composants.dart';
import '../commun/dialogues.dart';
import '../theme.dart';

/// Seuils des mentions et des décisions, propres à chaque année scolaire.
/// Modifiables à tout moment, sans toucher au code de l'application.
class OngletResultats extends StatelessWidget {
  const OngletResultats({super.key, required this.etat});

  final EtatApp etat;

  @override
  Widget build(BuildContext context) {
    final anneeId = etat.anneeId;
    if (anneeId == null) {
      return const MessageVide(
        'Créez d\'abord une année scolaire (onglet « Années scolaires »).',
        icone: Icons.event_outlined,
      );
    }
    return Chargeur<ConfigResultats>(
      cle: (anneeId, etat.version),
      charger: () => etat.services.configs.lire(anneeId),
      builder: (context, config) => _EditeurResultats(
        // Nouvelle clé = nouvel éditeur quand on change d'année ou après
        // un enregistrement : les champs repartent de la base. La clé suit les
        // données réellement relues, pas le compteur de version (sinon
        // l'éditeur reprendrait les anciennes valeurs pendant la relecture).
        key: ValueKey('resultats-$anneeId-${identityHashCode(config)}'),
        etat: etat,
        anneeId: anneeId,
        config: config,
      ),
    );
  }
}

class _LignePalier {
  _LignePalier(int seuilInitial, String libelleInitial)
      : seuil = TextEditingController(text: formaterCentiemes(seuilInitial)),
        libelle = TextEditingController(text: libelleInitial);

  /// Ligne vide, pour un palier à compléter.
  _LignePalier.vide()
      : seuil = TextEditingController(),
        libelle = TextEditingController();

  final TextEditingController seuil;
  final TextEditingController libelle;

  void dispose() {
    seuil.dispose();
    libelle.dispose();
  }
}

class _EditeurResultats extends StatefulWidget {
  const _EditeurResultats({
    super.key,
    required this.etat,
    required this.anneeId,
    required this.config,
  });

  final EtatApp etat;
  final int anneeId;
  final ConfigResultats config;

  @override
  State<_EditeurResultats> createState() => _EditeurResultatsState();
}

class _EditeurResultatsState extends State<_EditeurResultats> {
  final TextEditingController _admission = TextEditingController();
  final TextEditingController _bon = TextEditingController();
  List<_LignePalier> _mentions = [];
  List<_LignePalier> _decisionsPeriode = [];
  List<_LignePalier> _decisionsAnnee = [];
  bool _absenceZero = false;
  bool _periodeComplete = false;
  FormuleSemestre _formule = FormuleSemestre.a;

  /// Lignes retirées : leurs contrôleurs sont libérés à la fermeture de
  /// l'écran seulement, pour ne pas toucher à un champ encore affiché.
  final List<_LignePalier> _retirees = [];

  /// Une année archivée n'est jamais modifiée : tout l'écran est en lecture seule.
  bool get _verrouille => widget.etat.anneeCourante?.archivee ?? false;

  @override
  void initState() {
    super.initState();
    _remplir(widget.config);
  }

  @override
  void dispose() {
    _admission.dispose();
    _bon.dispose();
    for (final l in [..._mentions, ..._decisionsPeriode, ..._decisionsAnnee, ..._retirees]) {
      l.dispose();
    }
    super.dispose();
  }

  static List<_LignePalier> _lignes(List<Palier> paliers) => [
        for (final p in paliers) _LignePalier(p.seuil, p.libelle),
      ];

  void _remplir(ConfigResultats c) {
    _retirees.addAll([..._mentions, ..._decisionsPeriode, ..._decisionsAnnee]);
    _admission.text = formaterCentiemes(c.seuilAdmission);
    _bon.text = formaterCentiemes(c.seuilBon);
    _mentions = _lignes(c.mentions);
    _decisionsPeriode = _lignes(c.decisionsPeriode);
    _decisionsAnnee = _lignes(c.decisionsAnnee);
    _absenceZero = c.absenceEgaleZero;
    _periodeComplete = c.exigerPeriodeComplete;
    _formule = c.formuleSemestre;
  }

  List<Palier> _lirePaliers(
    List<_LignePalier> lignes,
    String rubrique,
    List<String> erreurs,
  ) {
    final resultat = <Palier>[];
    for (final l in lignes) {
      final seuil = analyserDecimal(l.seuil.text, maxCentiemes: 2000);
      if (seuil == null) {
        erreurs.add('$rubrique : seuil « ${l.seuil.text} » invalide (nombre de 0 à 20).');
        continue;
      }
      resultat.add(Palier(seuil, l.libelle.text.trim()));
    }
    return resultat;
  }

  Future<void> _enregistrer() async {
    if (_verrouille) return;
    final erreurs = <String>[];
    final admission = analyserDecimal(_admission.text, maxCentiemes: 2000);
    final bon = analyserDecimal(_bon.text, maxCentiemes: 2000);
    if (admission == null) {
      erreurs.add('Seuil d\'admission invalide (nombre de 0 à 20).');
    }
    if (bon == null) {
      erreurs.add('Seuil « bon résultat » invalide (nombre de 0 à 20).');
    }
    final mentions = _lirePaliers(_mentions, 'Mentions', erreurs);
    final decisionsPeriode =
        _lirePaliers(_decisionsPeriode, 'Décisions (mois et trimestres)', erreurs);
    final decisionsAnnee = _lirePaliers(_decisionsAnnee, 'Décisions (année)', erreurs);

    if (erreurs.isNotEmpty || admission == null || bon == null) {
      afficherMessage(context, erreurs.join('\n'), erreur: true);
      return;
    }

    final config = ConfigResultats(
      seuilAdmission: admission,
      seuilBon: bon,
      mentions: mentions,
      decisionsPeriode: decisionsPeriode,
      decisionsAnnee: decisionsAnnee,
      absenceEgaleZero: _absenceZero,
      exigerPeriodeComplete: _periodeComplete,
      formuleSemestre: _formule,
    );
    if (_formule != widget.config.formuleSemestre) {
      final confirme = await confirmer(
        context,
        titre: 'Changer la formule du semestre ?',
        message:
            'Passer de « ${widget.config.formuleSemestre.libelle} » à « ${_formule.libelle} » '
            'recalcule les moyennes de semestre et d\'année de ${widget.etat.anneeCourante?.libelle ?? 'cette année'} : '
            'bulletins, classements, rangs et statistiques. Aucune note n\'est modifiée, '
            'et le retour à l\'ancienne formule est possible tant que l\'année n\'est pas archivée.'
            '${_formule == FormuleSemestre.c ? '\n\n${FormuleSemestre.avertissementEchelle}' : ''}',
        libelleConfirmer: 'Changer la formule',
        danger: true,
      );
      if (!confirme || !mounted) return;
    }
    final ok = await executer(
      context,
      () => widget.etat.services.configs.enregistrer(widget.anneeId, config),
      succes: 'Seuils enregistrés pour cette année scolaire.',
    );
    if (ok) widget.etat.donneesModifiees();
  }

  void _valeursParDefaut() {
    if (_verrouille) return;
    // La formule du semestre est un choix à part : elle n'est pas remise à zéro
    // par les valeurs par défaut des seuils et des règles.
    final formule = _formule;
    setState(() {
      _remplir(ConfigResultats.defaut);
      _formule = formule;
    });
    afficherMessage(
      context,
      'Valeurs par défaut chargées (la formule du semestre reste inchangée). '
      'Cliquez sur « Enregistrer » pour les appliquer.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final annee = widget.etat.anneeCourante;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        TitreSection(
          'Mentions et décisions',
          sousTitre:
              'Seuils propres à l\'année ${annee?.libelle ?? ''}. Les mentions et '
              'décisions sont calculées automatiquement à partir de ces valeurs.',
        ),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_verrouille)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 16),
                    child: Row(
                      key: Key('resultats_verrouille'),
                      children: [
                        Icon(Icons.lock_outline, size: 18, color: CouleursGesco.gris),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Année archivée : les seuils, les règles de calcul et la '
                            'formule du semestre ne peuvent plus être modifiés. '
                            'Rouvrez l\'année (Années scolaires) pour les changer.',
                            style: TextStyle(color: CouleursGesco.gris),
                          ),
                        ),
                      ],
                    ),
                  ),
                _carte(
                  titre: 'Admission et codes couleur',
                  enfants: [
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _admission,
                            enabled: !_verrouille,
                            decoration: champ(
                              'Moyenne minimale pour être admis(e)',
                              aide: 'Orange à partir de ce seuil, rouge en dessous',
                            ),
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: TextField(
                            controller: _bon,
                            enabled: !_verrouille,
                            decoration: champ(
                              'Moyenne à partir de laquelle le résultat est bon',
                              aide: 'Vert à partir de ce seuil',
                            ),
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                _carte(
                  titre: 'Règles de calcul',
                  aide: 'Ces règles s\'appliquent à tous les calculs de l\'année : '
                      'moyennes, rangs, classements et statistiques.',
                  enfants: [
                    SwitchListTile(
                      key: const Key('option_absence_zero'),
                      contentPadding: EdgeInsets.zero,
                      value: _absenceZero,
                      onChanged: _verrouille ? null : (v) => setState(() => _absenceZero = v),
                      title: const Text('Une absence compte pour zéro'),
                      subtitle: const Text(
                        'Désactivé : une absence est ignorée dans la moyenne '
                        '(jamais comptée comme zéro).',
                      ),
                    ),
                    SwitchListTile(
                      key: const Key('option_periode_complete'),
                      contentPadding: EdgeInsets.zero,
                      value: _periodeComplete,
                      onChanged: _verrouille ? null : (v) => setState(() => _periodeComplete = v),
                      title: const Text('Exiger tous les mois pour calculer une période'),
                      subtitle: const Text(
                        'Activé : pas de moyenne de période (trimestre, semestre ou '
                        'composition) tant qu\'un de ses mois n\'a pas de moyenne, ni de '
                        'moyenne annuelle tant qu\'une période n\'en a pas.',
                      ),
                    ),
                  ],
                ),
                _carteFormule(),
                _carte(
                  titre: 'Mentions',
                  aide:
                      'La mention la plus haute atteinte est retenue. '
                      'En dessous du premier seuil, aucune mention.',
                  enfants: _editeurPaliers(
                    _mentions,
                    libelleSeuil: 'Moyenne ≥',
                    libelleTexte: 'Mention',
                  ),
                ),
                _carte(
                  titre: 'Décisions des mois et des trimestres',
                  aide: 'Prévoyez un palier à 0,00 pour couvrir toutes les moyennes.',
                  enfants: _editeurPaliers(
                    _decisionsPeriode,
                    libelleSeuil: 'Moyenne ≥',
                    libelleTexte: 'Décision',
                  ),
                ),
                _carte(
                  titre: 'Décisions annuelles',
                  aide: 'Prévoyez un palier à 0,00 pour couvrir toutes les moyennes.',
                  enfants: _editeurPaliers(
                    _decisionsAnnee,
                    libelleSeuil: 'Moyenne ≥',
                    libelleTexte: 'Décision',
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      key: const Key('enregistrer_resultats'),
                      onPressed: _verrouille ? null : _enregistrer,
                      icon: const Icon(Icons.save),
                      label: const Text('Enregistrer'),
                    ),
                    OutlinedButton.icon(
                      key: const Key('valeurs_par_defaut'),
                      onPressed: _verrouille ? null : _valeursParDefaut,
                      icon: const Icon(Icons.restart_alt),
                      label: const Text('Valeurs par défaut'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Réglage de la formule de la moyenne de semestre (collège et lycée).
  /// Propre à l'année scolaire ; verrouillé quand l'année est archivée.
  Widget _carteFormule() {
    return _carte(
      titre: 'Formule de la moyenne de semestre (collège et lycée)',
      aide: 'Semestre 1 : octobre, novembre, décembre + Compo 1 (janvier). '
          'Semestre 2 : février, mars, avril, mai + Compo 2 (juin). '
          'La Compo compte double. La formule choisie s\'applique aussi à la '
          'moyenne annuelle, calculée à partir des moyennes de semestre.',
      enfants: [
        for (final f in FormuleSemestre.values)
          _OptionFormule(
            key: Key('formule_${f.code}'),
            formule: f,
            choisie: _formule == f,
            actif: !_verrouille,
            onChoisir: () => setState(() => _formule = f),
          ),
        const SizedBox(height: 8),
        const Text(
          'Exemple : Compo 18 ; mois 14, 15,33 et 16.  '
          'Formule A = 17,04  ·  Formule B = 16,27  ·  Formule C = 27,11.',
          key: Key('formule_exemple'),
          style: TextStyle(color: CouleursGesco.gris),
        ),
        if (_formule == FormuleSemestre.c)
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: BandeauAvertissement(
              FormuleSemestre.avertissementEchelle,
              key: Key('formule_avertissement_c'),
            ),
          ),
      ],
    );
  }

  Widget _carte({
    required String titre,
    String? aide,
    required List<Widget> enfants,
  }) {
    return Carte(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(titre, style: Theme.of(context).textTheme.titleMedium),
            if (aide != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(aide, style: const TextStyle(color: CouleursGesco.gris)),
              ),
            const SizedBox(height: 16),
            ...enfants,
          ],
        ),
      ),
    );
  }

  List<Widget> _editeurPaliers(
    List<_LignePalier> lignes, {
    required String libelleSeuil,
    required String libelleTexte,
  }) {
    return [
      for (var i = 0; i < lignes.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            children: [
              SizedBox(
                width: 150,
                child: TextField(
                  controller: lignes[i].seuil,
                  enabled: !_verrouille,
                  decoration: champ(libelleSeuil),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: lignes[i].libelle,
                  enabled: !_verrouille,
                  decoration: champ(libelleTexte),
                ),
              ),
              IconButton(
                tooltip: 'Retirer ce palier',
                onPressed: _verrouille
                    ? null
                    : () => setState(() {
                          _retirees.add(lignes.removeAt(i));
                        }),
                icon: const Icon(Icons.delete_outline, color: CouleursGesco.rouge),
              ),
            ],
          ),
        ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: _verrouille ? null : () => setState(() => lignes.add(_LignePalier.vide())),
          icon: const Icon(Icons.add),
          label: const Text('Ajouter un palier'),
        ),
      ),
    ];
  }
}

/// Une option de formule : pastille de choix, libellé et description.
class _OptionFormule extends StatelessWidget {
  const _OptionFormule({
    super.key,
    required this.formule,
    required this.choisie,
    required this.actif,
    required this.onChoisir,
  });

  final FormuleSemestre formule;
  final bool choisie;
  final bool actif;
  final VoidCallback onChoisir;

  @override
  Widget build(BuildContext context) {
    final couleur = actif ? CouleursGesco.texte : CouleursGesco.gris;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: choisie,
      enabled: actif,
      label: formule.libelle,
      child: InkWell(
        onTap: actif ? onChoisir : null,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                choisie ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                color: choisie && actif ? CouleursGesco.bleu : CouleursGesco.gris,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      formule.libelle,
                      style: TextStyle(fontWeight: FontWeight.w600, color: couleur),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      formule.description,
                      style: const TextStyle(color: CouleursGesco.gris),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
