import 'package:flutter/material.dart';

import '../../app/etat_app.dart';
import '../../domain/arrondi.dart';
import '../../domain/calendrier.dart';
import '../../domain/formules_calcul.dart';
import '../../domain/niveaux.dart';
import '../../domain/periodes.dart';
import '../../domain/permissions.dart';
import '../commun/chargeur.dart';
import '../commun/composants.dart';
import '../commun/dialogues.dart';
import '../theme.dart';

/// Formules de calcul : l'administrateur écrit, pour chaque cycle, la formule
/// de la moyenne de chaque période (semestre, trimestre, composition) et de
/// l'année. GESCO les vérifie, les teste sur des notes fictives, puis les
/// applique partout (résultats, classements, bulletins, exports).
///
/// Sans formules activées, le cycle suit le modèle GESCO.
class OngletFormules extends StatefulWidget {
  const OngletFormules({super.key, required this.etat});

  final EtatApp etat;

  @override
  State<OngletFormules> createState() => _OngletFormulesState();
}

/// Clé du calendrier général (classes sans cycle).
const String _cleGeneral = 'general';

class _DonneesFormules {
  const _DonneesFormules(this.calendrier, this.autresClasses, this.formuleSemestre);

  final Calendrier calendrier;

  /// Vrai si une classe de l'année n'est rattachée à aucun cycle.
  final bool autresClasses;

  /// Code (A, B ou C) de la formule des semestres de l'année : le modèle GESCO
  /// actuel, qui sert de point de départ.
  final String formuleSemestre;
}

class _OngletFormulesState extends State<OngletFormules> {
  String _cycle = Cycle.primaire.cle;

  @override
  Widget build(BuildContext context) {
    final etat = widget.etat;
    final anneeId = etat.anneeId;
    if (anneeId == null) {
      return const MessageVide(
        'Créez d\'abord une année scolaire (onglet « Années scolaires »).',
        icone: Icons.event_outlined,
      );
    }
    final cycle = Cycle.depuisCle(_cycle);
    return Chargeur<_DonneesFormules>(
      cle: (anneeId, etat.version, _cycle),
      charger: () async {
        final services = etat.services;
        final classes = await services.classes.lister(anneeId);
        final config = await services.configs.lire(anneeId);
        return _DonneesFormules(
          await services.calendriers.lire(anneeId, cycle: cycle),
          classes.any((c) => c.classe.cycle == null),
          config.formuleSemestre.code,
        );
      },
      builder: (context, donnees) => _EditeurFormules(
        // La clé suit les données réellement chargées : après un enregistrement,
        // l'éditeur repart de la base, jamais des anciennes valeurs.
        key: ValueKey('formules-$anneeId-$_cycle-${identityHashCode(donnees)}'),
        etat: etat,
        anneeId: anneeId,
        calendrier: donnees.calendrier,
        cycle: cycle,
        autresClasses: donnees.autresClasses,
        formuleSemestre: donnees.formuleSemestre,
        surCycle: (cle) => setState(() => _cycle = cle),
      ),
    );
  }
}

class _EditeurFormules extends StatefulWidget {
  const _EditeurFormules({
    super.key,
    required this.etat,
    required this.anneeId,
    required this.calendrier,
    required this.cycle,
    required this.autresClasses,
    required this.formuleSemestre,
    required this.surCycle,
  });

  final EtatApp etat;
  final int anneeId;
  final Calendrier calendrier;

  /// Cycle dont on règle les formules ; null : calendrier général.
  final Cycle? cycle;
  final bool autresClasses;
  final String formuleSemestre;
  final void Function(String cle) surCycle;

  @override
  State<_EditeurFormules> createState() => _EditeurFormulesState();
}

/// Moyennes mensuelles fictives proposées pour le test (modifiables).
const Map<int, String> _notesExemple = {
  10: '12',
  11: '13,5',
  12: '11',
  1: '14',
  2: '12,5',
  3: '15',
  4: '13',
  5: '12',
  6: '16',
};

class _EditeurFormulesState extends State<_EditeurFormules> {
  late bool _personnalise;
  String _modele = '';
  final Map<String, TextEditingController> _champs = {};
  late final TextEditingController _annee;
  final Map<int, TextEditingController> _notesTest = {};

  /// Champ de formule où les boutons d'aide insèrent leur texte.
  TextEditingController? _dernier;

  List<PeriodeFormule> get _structure => widget.calendrier.periodesFormules;
  String get _prefixe => widget.calendrier.prefixePeriode;

  @override
  void initState() {
    super.initState();
    final enregistrees = widget.calendrier.formules;
    _personnalise = enregistrees != null;
    final depart = enregistrees ?? _formulesDeDepart();
    _modele = depart.modele;
    for (final p in _structure) {
      _champs[p.cle] = TextEditingController(text: depart.periodes[p.cle] ?? '');
    }
    _annee = TextEditingController(text: depart.annee);
    for (final m in widget.calendrier.moisDeSaisie) {
      _notesTest[m] = TextEditingController(text: _notesExemple[m] ?? '12');
    }
    _dernier = _champs.values.isEmpty ? _annee : _champs.values.first;
  }

  @override
  void dispose() {
    for (final c in _champs.values) {
      c.dispose();
    }
    for (final c in _notesTest.values) {
      c.dispose();
    }
    _annee.dispose();
    super.dispose();
  }

  /// Formules qui reproduisent le modèle GESCO du cycle, pour partir de ce qui
  /// s'applique déjà : formule A, B ou C de l'année quand les périodes ont une
  /// composition, sinon la moyenne des mois.
  FormulesCalcul _formulesDeDepart() {
    final structure = _structure;
    final cles = FormulesCalcul.modelesPour(structure).map((m) => m.cle).toSet();
    final voulue = 'formule_${widget.formuleSemestre.toLowerCase()}';
    final cle = cles.contains(voulue) ? voulue : 'moyenne_mois';
    return FormulesCalcul.depuisModele(cle, structure, prefixe: _prefixe)!;
  }

  FormulesCalcul _candidat() => FormulesCalcul(
        periodes: {
          for (final p in _structure) p.cle: _champs[p.cle]!.text.trim(),
        },
        annee: _annee.text.trim(),
        modele: _modele,
      );

  void _appliquerModele(String cle) {
    final f = FormulesCalcul.depuisModele(cle, _structure, prefixe: _prefixe);
    if (f == null) return;
    setState(() {
      for (final p in _structure) {
        _champs[p.cle]!.text = f.periodes[p.cle] ?? '';
      }
      _annee.text = f.annee;
      _modele = f.modele;
    });
  }

  /// Insère [texte] à la place du curseur dans le dernier champ touché.
  void _inserer(String texte) {
    final c = _dernier;
    if (c == null) return;
    final selection = c.selection;
    final debut = selection.isValid ? selection.start : c.text.length;
    final fin = selection.isValid ? selection.end : c.text.length;
    setState(() {
      c.value = TextEditingValue(
        text: c.text.replaceRange(debut, fin, texte),
        selection: TextSelection.collapsed(offset: debut + texte.length),
      );
    });
  }

  int? _noteTest(int mois) {
    final c = _notesTest[mois];
    return c == null ? null : analyserNote(c.text);
  }

  Future<void> _activer() async {
    final candidat = _candidat();
    if (candidat.erreurs(_structure).isNotEmpty) return;
    if (widget.calendrier.formules != candidat) {
      final ok = await confirmer(
        context,
        titre: 'Activer ces formules ?',
        message: 'Les moyennes des périodes et de l\'année (${_nomCycle(widget.cycle)}) '
            'seront recalculées avec ces formules pour cette année scolaire : '
            'résultats, classements et bulletins. Les autres années scolaires ne '
            'changent pas. Les notes saisies ne sont jamais modifiées.',
        libelleConfirmer: 'Activer les formules',
      );
      if (!ok || !mounted) return;
    }
    final reussi = await executer(
      context,
      () async {
        final services = widget.etat.services;
        // On repart du calendrier enregistré : seules les formules changent.
        final actuel = await services.calendriers.lire(
          widget.anneeId,
          cycle: widget.cycle,
        );
        await services.calendriers.enregistrer(
          widget.anneeId,
          actuel.copyWith(formules: candidat),
          cycle: widget.cycle,
        );
      },
      succes: 'Formules activées (${_nomCycle(widget.cycle)}) pour cette année '
          'scolaire.',
    );
    if (reussi) widget.etat.donneesModifiees();
  }

  Future<void> _revenirAuModele() async {
    final ok = await confirmer(
      context,
      titre: 'Revenir au modèle GESCO ?',
      message: 'Les formules de ce cycle (${_nomCycle(widget.cycle)}) sont retirées : '
          'les moyennes sont de nouveau calculées par le modèle GESCO. Les notes '
          'saisies ne sont jamais modifiées.',
      libelleConfirmer: 'Revenir au modèle',
    );
    if (!ok || !mounted) return;
    final reussi = await executer(
      context,
      () async {
        final services = widget.etat.services;
        final actuel = await services.calendriers.lire(
          widget.anneeId,
          cycle: widget.cycle,
        );
        await services.calendriers.enregistrer(
          widget.anneeId,
          actuel.copyWith(sansFormules: true),
          cycle: widget.cycle,
        );
      },
      succes: 'Modèle GESCO rétabli (${_nomCycle(widget.cycle)}).',
    );
    if (reussi) widget.etat.donneesModifiees();
  }

  static String _nomCycle(Cycle? cycle) => cycle?.libelle ?? 'Autres classes';

  String _descriptionModeleGesco() {
    switch (widget.calendrier.type) {
      case TypePeriodes.compositions:
        return 'Modèle GESCO : la moyenne d\'une composition est la moyenne des '
            'notes du mois de la composition ; la note finale est la moyenne des '
            'moyennes des compositions.';
      case TypePeriodes.semestresCompo:
        return 'Modèle GESCO : moyenne d\'un semestre = (2 × composition + moyenne '
            'des autres mois) ÷ 3 ; moyenne de l\'année = (semestre 1 + semestre 2) '
            '÷ 2. La variante exacte (A, B ou C) se choisit dans l\'onglet « Mentions '
            'et décisions » (année en cours : formule ${widget.formuleSemestre}).';
      default:
        return 'Modèle GESCO : la moyenne d\'une période est la moyenne de ses mois ; '
            'la moyenne de l\'année est la moyenne des moyennes des périodes.';
    }
  }

  @override
  Widget build(BuildContext context) {
    final annee = widget.etat.anneeCourante;
    final archivee = annee?.archivee ?? false;
    final autorise = widget.etat.peut(Permission.parametresGerer);
    final modifiable = autorise && !archivee;
    final structure = _structure;
    final candidat = _candidat();
    final erreurs = candidat.erreurs(structure);
    final peutDepasser = erreurs.isEmpty &&
        (structure.any(candidat.periodePeutDepasserVingt) ||
            candidat.anneePeutDepasserVingt(structure));
    final enregistrees = widget.calendrier.formules;

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        TitreSection(
          'Formules de calcul',
          sousTitre: 'Écrivez la formule de la moyenne de chaque période et de '
              'l\'année ${annee?.libelle ?? ''}, cycle par cycle. GESCO la vérifie, '
              'la teste sur des notes fictives, puis l\'applique. Les formules sont '
              'propres à l\'année scolaire : les années passées ne changent pas.',
        ),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _carte(
                  titre: 'Cycle d\'études',
                  aide: 'Chaque cycle a ses propres formules. Changer de cycle '
                      'abandonne les modifications non enregistrées.',
                  enfants: [
                    SegmentedButton<String>(
                      showSelectedIcon: false,
                      segments: [
                        for (final c in Cycle.values)
                          ButtonSegment(
                            value: c.cle,
                            label: Text(c.libelle, key: Key('cycle_formules_${c.cle}')),
                          ),
                        if (widget.autresClasses || widget.cycle == null)
                          const ButtonSegment(
                            value: _cleGeneral,
                            label: Text(
                              'Autres classes',
                              key: Key('cycle_formules_general'),
                            ),
                          ),
                      ],
                      selected: {widget.cycle?.cle ?? _cleGeneral},
                      onSelectionChanged: (choix) => widget.surCycle(choix.first),
                    ),
                  ],
                ),
                if (archivee)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 16),
                    child: BandeauAvertissement(
                      'Cette année scolaire est archivée : ses formules de calcul ne '
                      'peuvent plus être modifiées. Rouvrez l\'année (Paramètres > '
                      'Années scolaires) pour les changer.',
                      key: Key('formules_annee_archivee'),
                    ),
                  )
                else if (!autorise)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 16),
                    child: BandeauAvertissement(
                      'Seul un administrateur peut modifier les formules de calcul.',
                      key: Key('formules_lecture_seule'),
                    ),
                  ),
                _carte(
                  titre: 'Méthode de calcul',
                  aide: 'La moyenne d\'un mois reste la moyenne des notes, pondérée '
                      'par les coefficients (réglage « Périodes »). La formule sert à '
                      'combiner les mois en moyenne de période, puis les périodes en '
                      'moyenne de l\'année.',
                  enfants: [
                    SegmentedButton<bool>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(
                          value: false,
                          label: Text('Modèle GESCO', key: Key('methode_gesco')),
                        ),
                        ButtonSegment(
                          value: true,
                          label: Text(
                            'Mes formules',
                            key: Key('methode_formules'),
                          ),
                        ),
                      ],
                      selected: {_personnalise},
                      onSelectionChanged: modifiable
                          ? (choix) => setState(() => _personnalise = choix.first)
                          : null,
                    ),
                    const SizedBox(height: 12),
                    if (!_personnalise)
                      Text(
                        '${_descriptionModeleGesco()} Ce modèle n\'est pas présenté '
                        'comme une règle officielle : il applique les consignes '
                        'données pour GESCO.',
                        key: const Key('description_modele_gesco'),
                      ),
                    if (enregistrees != null && !_personnalise)
                      const Padding(
                        padding: EdgeInsets.only(top: 12),
                        child: Text(
                          'Des formules sont actuellement activées pour ce cycle : '
                          'revenez au modèle GESCO pour les retirer.',
                          style: TextStyle(color: CouleursGesco.orange),
                          key: Key('formules_actives_signal'),
                        ),
                      ),
                  ],
                ),
                if (_personnalise) ...[
                  _carte(
                    titre: 'Point de départ',
                    aide: 'Choisissez un modèle : il remplit les formules ci-dessous, '
                        'que vous pouvez ensuite modifier librement.',
                    enfants: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final m in FormulesCalcul.modelesPour(structure))
                            ActionChip(
                              key: Key('modele_${m.cle}'),
                              label: Text(m.nom),
                              onPressed: modifiable ? () => _appliquerModele(m.cle) : null,
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      for (final m in FormulesCalcul.modelesPour(structure))
                        if (m.nom == _modele)
                          Text(
                            '${m.nom} : ${m.description}',
                            style: const TextStyle(color: CouleursGesco.gris),
                            key: const Key('description_modele'),
                          ),
                      if (_modele.isNotEmpty &&
                          FormulesCalcul.modelesPour(structure).every((m) => m.nom != _modele))
                        Text(
                          'Point de départ : $_modele',
                          style: const TextStyle(color: CouleursGesco.gris),
                        ),
                    ],
                  ),
                  _carte(
                    titre: 'Formules',
                    aide: 'Mois : octobre, novembre, décembre, janvier, février, '
                        'mars, avril, mai, juin (la moyenne de l\'élève ce mois-là). '
                        'Opérations : + - * / et parenthèses. Fonctions : moy(a; b), '
                        'somme(a; b), min(a; b), max(a; b), arrondi(x) : séparez les '
                        'valeurs par un point-virgule. Une note qui manque donne '
                        '« pas de moyenne » (jamais zéro), sauf dans moy, somme, min '
                        'et max qui l\'ignorent.',
                    enfants: [
                      for (final p in structure) ...[
                        _champFormule(
                          cle: 'formule_${p.cle}',
                          titre: 'Moyenne : ${p.libelle}',
                          controleur: _champs[p.cle]!,
                          modifiable: modifiable,
                          indication: _indicationPeriode(p),
                          erreurs: candidat.erreursPeriode(p),
                        ),
                        const SizedBox(height: 16),
                      ],
                      _champFormule(
                        cle: 'formule_annee',
                        titre: 'Moyenne de l\'année',
                        controleur: _annee,
                        modifiable: modifiable,
                        indication: 'Périodes : ${_nomsPeriodes(structure)}.',
                        erreurs: candidat.erreursAnnee(structure),
                      ),
                      const SizedBox(height: 16),
                      if (modifiable) ..._aides(structure),
                      if (peutDepasser)
                        const Padding(
                          padding: EdgeInsets.only(top: 8),
                          child: BandeauAvertissement(
                            FormulesCalcul.avertissementEchelle,
                            key: Key('avertissement_formules_echelle'),
                          ),
                        ),
                    ],
                  ),
                  _carte(
                    titre: 'Tester avec des notes fictives',
                    aide: 'Entrez des moyennes mensuelles inventées (une case vide = '
                        'pas de note) : GESCO calcule les moyennes de période et de '
                        'l\'année avec les formules ci-dessus, sans rien enregistrer.',
                    enfants: _test(structure),
                  ),
                  if (modifiable)
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        FilledButton.icon(
                          key: const Key('activer_formules'),
                          onPressed: erreurs.isEmpty ? _activer : null,
                          icon: const Icon(Icons.check_circle_outline),
                          label: const Text('Valider et activer les formules'),
                        ),
                        if (enregistrees != null)
                          OutlinedButton.icon(
                            key: const Key('retirer_formules'),
                            onPressed: _revenirAuModele,
                            icon: const Icon(Icons.restore),
                            label: const Text('Revenir au modèle GESCO'),
                          ),
                      ],
                    ),
                  if (modifiable && erreurs.isNotEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text(
                        'Les formules ne peuvent être activées que lorsqu\'elles sont '
                        'toutes correctes : corrigez les messages en rouge.',
                        style: TextStyle(color: CouleursGesco.gris),
                        key: Key('formules_activation_bloquee'),
                      ),
                    ),
                ] else if (modifiable && enregistrees != null)
                  FilledButton.icon(
                    key: const Key('retirer_formules'),
                    onPressed: _revenirAuModele,
                    icon: const Icon(Icons.restore),
                    label: const Text('Revenir au modèle GESCO'),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  String _nomsPeriodes(List<PeriodeFormule> structure) {
    final noms = [
      for (var i = 0; i < structure.length; i++)
        '$_prefixe${i + 1} (${structure[i].libelle})',
    ];
    return noms.join(', ');
  }

  String _indicationPeriode(PeriodeFormule p) {
    final mois = [
      for (final m in moisScolaires)
        if (p.mois.contains(m)) nomVariableMois(m),
    ].join(', ');
    final compo = p.moisCompo;
    return 'Mois de cette période : $mois.'
        '${compo == null ? '' : ' « compo » désigne ${nomVariableMois(compo)}.'}';
  }

  Widget _champFormule({
    required String cle,
    required String titre,
    required TextEditingController controleur,
    required bool modifiable,
    required String indication,
    required List<String> erreurs,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          key: Key(cle),
          controller: controleur,
          enabled: modifiable,
          decoration: champ(titre),
          onTap: () => _dernier = controleur,
          onChanged: (_) => setState(() => _dernier = controleur),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(indication, style: const TextStyle(color: CouleursGesco.gris)),
        ),
        for (var i = 0; i < erreurs.length; i++)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              erreurs[i],
              key: Key('erreur_${cle}_$i'),
              style: const TextStyle(color: CouleursGesco.rouge),
            ),
          ),
      ],
    );
  }

  /// Boutons d'aide à l'écriture : mois, périodes, fonctions, opérateurs.
  List<Widget> _aides(List<PeriodeFormule> structure) {
    Widget groupe(String titre, List<String> textes, {String prefixeCle = 'ins_'}) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(titre, style: const TextStyle(color: CouleursGesco.gris)),
            const SizedBox(height: 4),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final t in textes)
                  ActionChip(
                    key: Key('$prefixeCle$t'),
                    label: Text(t.trim()),
                    onPressed: () => _inserer(t),
                  ),
              ],
            ),
          ],
        ),
      );
    }

    return [
      const Text(
        'Aide à l\'écriture : touchez un bouton pour l\'insérer dans le champ que vous '
        'venez de modifier.',
        style: TextStyle(color: CouleursGesco.gris),
      ),
      const SizedBox(height: 8),
      groupe('Mois', [
        for (final m in widget.calendrier.moisDeSaisie) nomVariableMois(m),
      ]),
      groupe('Périodes (formule de l\'année)', [
        for (var i = 0; i < structure.length; i++) '$_prefixe${i + 1}',
      ]),
      groupe('Fonctions', ['moy(', 'somme(', 'min(', 'max(', 'arrondi(']),
      groupe('Opérateurs', [' + ', ' - ', ' * ', ' / ', '(', ')', '; ']),
    ];
  }

  List<Widget> _test(List<PeriodeFormule> structure) {
    final candidat = _candidat();
    final valeursPeriodes = <int?>[];
    final lignes = <Widget>[];
    for (final p in structure) {
      final v = FormulesCalcul.calculerPeriode(
        candidat.periodes[p.cle] ?? '',
        p,
        _noteTest,
      );
      valeursPeriodes.add(v);
      lignes.add(_ligneResultat('test_resultat_${p.cle}', p.libelle, v));
    }
    final anneeValeur = FormulesCalcul.calculerAnnee(candidat.annee, valeursPeriodes);
    lignes.add(_ligneResultat('test_resultat_annee', 'Année', anneeValeur));
    return [
      Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final m in widget.calendrier.moisDeSaisie)
            SizedBox(
              width: 150,
              child: TextField(
                key: Key('test_mois_$m'),
                controller: _notesTest[m],
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: champ(libelleMois(m)),
                onChanged: (_) => setState(() {}),
              ),
            ),
        ],
      ),
      const SizedBox(height: 16),
      ...lignes,
      const Padding(
        padding: EdgeInsets.only(top: 8),
        child: Text(
          '« pas de moyenne » : la formule est incorrecte ou une note qu\'elle utilise '
          'manque.',
          style: TextStyle(color: CouleursGesco.gris),
        ),
      ),
    ];
  }

  Widget _ligneResultat(String cle, String libelle, int? centiemes) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        '$libelle : ${centiemes == null ? 'pas de moyenne' : formaterCentiemes(centiemes)}',
        key: Key(cle),
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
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
}
