import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/calcul_classe.dart';
import '../../app/etat_app.dart';
import '../../documents/ouvrir_document.dart';
import '../../documents/polices_pdf.dart';
import '../../domain/arrondi.dart';
import '../../domain/calendrier.dart';
import '../../domain/modeles.dart';
import '../../domain/moteur_resultats.dart' show avertissementEchelle;
import '../../domain/niveaux.dart';
import '../../domain/permissions.dart';
import '../../domain/statistiques.dart';
import '../commun/chargeur.dart';
import '../commun/choix.dart';
import '../commun/composants.dart';
import '../notes/choix_classe.dart';
import '../theme.dart';
import 'vue_appreciations.dart';
import 'vue_bulletins.dart';

enum _Vue { eleves, classes, appreciations, bulletins }

class _DonneesResultats {
  const _DonneesResultats({this.calculs = const []});

  /// Une entrée par classe ; chacune porte le calendrier de son cycle.
  final List<CalculClasse> calculs;
}

/// Résultats et classements : moyennes, rangs (avec ex æquo), mentions et
/// décisions des élèves d'une classe, et comparaison des classes, pour un mois,
/// une période, une séquence ou l'année entière.
class PageResultats extends StatefulWidget {
  const PageResultats({
    super.key,
    required this.etat,
    required this.allerAuxParametres,
    this.maintenant,
    this.ouvreur = ouvrirFichier,
    this.dossierDocuments,
    this.chargerPolices = PolicesPdf.charger,
  });

  final EtatApp etat;
  final VoidCallback allerAuxParametres;

  /// Ouverture des PDF dans le lecteur du système, dossier d'enregistrement et
  /// chargement des polices : remplaçables dans les tests.
  final Ouvreur ouvreur;
  final Directory? dossierDocuments;
  final Future<PolicesPdf> Function() chargerPolices;

  /// Horloge (remplaçable dans les tests) : sert à choisir la période affichée
  /// au départ.
  final DateTime Function()? maintenant;

  @override
  State<PageResultats> createState() => _PageResultatsState();
}

/// Clé du groupe des classes qui ne sont rattachées à aucun cycle.
const String _sansCycle = 'autres';

String _cleGroupe(CalculClasse c) => c.classe.classe.cycle?.cle ?? _sansCycle;

class _PageResultatsState extends State<PageResultats> {
  _Vue _vue = _Vue.eleves;
  int? _classeId;
  String? _cle;

  /// Cycle comparé dans la vue « Classes » (cycle.cle ou [_sansCycle]).
  String? _groupe;

  /// Matière du classement ; null = moyenne générale.
  int? _matiereId;

  Future<_DonneesResultats> _charger() async {
    final anneeId = widget.etat.anneeId;
    if (anneeId == null) return const _DonneesResultats();
    final services = widget.etat.services;
    final calculs = await chargerToutesLesClasses(services, anneeId);
    return _DonneesResultats(calculs: calculs);
  }

  @override
  Widget build(BuildContext context) {
    final etat = widget.etat;
    if (!etat.peut(Permission.resultatsVoir)) {
      return const MessageVide(
        'Votre compte n\'a pas le droit de consulter les résultats.',
        icone: Icons.lock_outline,
      );
    }
    return Chargeur<_DonneesResultats>(
      cle: (etat.anneeId, etat.version),
      charger: _charger,
      builder: _contenu,
    );
  }

  Widget _sansDonnees(String message, IconData icone) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          MessageVide(message, icone: icone),
          FilledButton.icon(
            onPressed: widget.allerAuxParametres,
            icon: const Icon(Icons.settings),
            label: const Text('Ouvrir les paramètres'),
          ),
        ],
      ),
    );
  }

  List<(String, String)> _optionsPortee(Calendrier c) => [
        for (final p in c.periodes) (p.cle, p.libelle),
        (cleAnnee, 'Année entière'),
        for (final s in c.sequences) (s.cle, s.libelle),
        for (final m in c.moisDeSaisie) ('m$m', c.libelleDuMois(m)),
      ];

  Widget _contenu(BuildContext context, _DonneesResultats d) {
    final annee = widget.etat.anneeCourante;
    if (annee == null) {
      return _sansDonnees(
        'Aucune année scolaire. Créez-en une dans les paramètres.',
        Icons.event_outlined,
      );
    }
    if (d.calculs.isEmpty) {
      return _sansDonnees(
        'Aucune classe pour cette année scolaire. Créez des classes, leurs '
        'matières et leurs coefficients dans les paramètres.',
        Icons.school_outlined,
      );
    }

    // Choix courants : repli sur une valeur valide si la précédente a disparu
    // (classe supprimée, séquences désactivées...).
    final calcul = d.calculs.firstWhere(
      (c) => c.classe.classe.id == _classeId,
      orElse: () => d.calculs.first,
    );
    // Les périodes dépendent du cycle : trois compositions en maternelle et au
    // primaire, deux semestres au collège et au lycée. La vue « Classes » ne compare que les classes d'un
    // même cycle (donc d'un même calendrier) ; les autres vues suivent la
    // classe choisie. Si la période choisie n'existe pas dans ce calendrier,
    // on revient à la période en cours.
    final groupes = <String, List<CalculClasse>>{};
    for (final cy in [...Cycle.values.map((c) => c.cle), _sansCycle]) {
      final liste = [for (final c in d.calculs) if (_cleGroupe(c) == cy) c];
      if (liste.isNotEmpty) groupes[cy] = liste;
    }
    final groupe = groupes.containsKey(_groupe) ? _groupe! : groupes.keys.first;
    final comparees = groupes[groupe]!;
    final calendrier =
        (_vue == _Vue.classes ? comparees.first : calcul).calendrier;
    final maintenant = (widget.maintenant ?? DateTime.now)();
    final cle = (_cle != null && calendrier.portee(_cle!) != null)
        ? _cle!
        : (calendrier.periodeEnCours(maintenant.month)?.cle ?? cleAnnee);
    final portee = calendrier.portee(cle)!;
    final matiereId =
        calcul.matieres.any((m) => m.id == _matiereId) ? _matiereId : null;

    final commandes = Wrap(
      spacing: 12,
      runSpacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SegmentedButton<_Vue>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: _Vue.eleves, label: Text('Élèves', key: Key('vue_eleves'))),
            ButtonSegment(value: _Vue.classes, label: Text('Classes', key: Key('vue_classes'))),
            ButtonSegment(
              value: _Vue.appreciations,
              label: Text('Appréciations', key: Key('vue_appreciations')),
            ),
            ButtonSegment(
              value: _Vue.bulletins,
              label: Text('Bulletins', key: Key('vue_bulletins')),
            ),
          ],
          selected: {_vue},
          onSelectionChanged: (s) => setState(() => _vue = s.first),
        ),
        if (_vue != _Vue.classes)
          ChoixClasse(
            classes: [for (final c in d.calculs) c.classe],
            classeId: calcul.classe.classe.id,
            surClasse: (id) => setState(() {
              _classeId = id;
              _matiereId = null;
            }),
          )
        else if (groupes.length > 1)
          SizedBox(
            width: 220,
            child: ChoixListe<String>(
              cleChamp: const Key('choix_cycle_classes'),
              libelle: 'Cycle comparé',
              valeur: groupe,
              options: [
                for (final cy in groupes.keys)
                  (cy, Cycle.depuisCle(cy)?.libelle ?? 'Autres classes'),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _groupe = v);
              },
            ),
          ),
        SizedBox(
          width: 220,
          child: ChoixListe<String>(
            cleChamp: const Key('choix_portee'),
            libelle: 'Période',
            valeur: cle,
            options: _optionsPortee(calendrier),
            onChanged: (v) {
              if (v != null) setState(() => _cle = v);
            },
          ),
        ),
        if (_vue == _Vue.eleves)
          SizedBox(
            width: 260,
            child: ChoixListe<int>(
              cleChamp: const Key('choix_classement'),
              libelle: 'Classer par',
              valeur: matiereId ?? 0,
              options: [
                (0, 'Moyenne générale'),
                for (final m in calcul.matieres) (m.id, m.nom),
              ],
              onChanged: (v) => setState(() => _matiereId = (v == null || v == 0) ? null : v),
            ),
          ),
      ],
    );

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        TitreSection(
          'Résultats et classements',
          sousTitre: 'Année ${annee.libelle} · moyennes, rangs, mentions et décisions.',
        ),
        const SizedBox(height: 16),
        commandes,
        const SizedBox(height: 16),
        // Formule C ou formule de l'administrateur : les moyennes de semestre et
        // d'année peuvent dépasser 20.
        if ((_vue == _Vue.classes ? comparees.first : calcul).echelleDepassable(portee)) ...[
          BandeauAvertissement(
            avertissementEchelle((_vue == _Vue.classes ? comparees.first : calcul).calendrier),
            key: const Key('avertissement_echelle'),
          ),
          const SizedBox(height: 16),
        ],
        if (_vue == _Vue.eleves)
          ..._vueEleves(calcul, portee, matiereId)
        else if (_vue == _Vue.classes)
          ..._vueClasses(comparees, portee)
        else if (_vue == _Vue.appreciations)
          VueAppreciations(
            etat: widget.etat,
            calcul: calcul,
            portee: portee,
            periodeLibelle: _optionsPortee(calendrier).firstWhere((o) => o.$1 == cle).$2,
          )
        else
          VueBulletins(
            // Nouvelle vue (et dernier document oublié) à chaque classe ou période.
            key: ValueKey('bulletins-${calcul.classe.classe.id}-$cle'),
            etat: widget.etat,
            calcul: calcul,
            portee: portee,
            periodeLibelle: _optionsPortee(calendrier).firstWhere((o) => o.$1 == cle).$2,
            ouvreur: widget.ouvreur,
            dossier: widget.dossierDocuments,
            chargerPolices: widget.chargerPolices,
          ),
      ],
    );
  }

  // ---------------------------------------------------------------- Élèves

  List<Widget> _vueEleves(CalculClasse calcul, Portee portee, int? matiereId) {
    final lignes = lignesClassement(calcul, portee, matiereId: matiereId);
    final matiere = matiereId == null
        ? null
        : calcul.matieres.firstWhere((m) => m.id == matiereId);
    return [
      if (matiere == null) _Synthese(stats: calcul.stats(portee)),
      if (matiere != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(
            'Classement dans la matière « ${matiere.nom} » (note sur 20).',
            key: const Key('classement_matiere'),
            style: const TextStyle(color: CouleursGesco.gris),
          ),
        ),
      const SizedBox(height: 12),
      if (lignes.isEmpty)
        const MessageVide(
          'Aucun élève dans cette classe. Inscrivez des élèves depuis la page Inscriptions.',
          icone: Icons.people_outline,
        )
      else
        _TableauEleves(
          lignes: lignes,
          config: calcul.config,
          avecDecision: matiereId == null,
          echelleDepassable: calcul.echelleDepassable(portee),
        ),
    ];
  }

  // ---------------------------------------------------------------- Classes

  List<Widget> _vueClasses(List<CalculClasse> calculs, Portee portee) {
    final resumes = comparerClasses(calculs, portee);
    return [
      const Padding(
        padding: EdgeInsets.only(bottom: 12),
        child: Text(
          'Les classes sont rangées d\'après la moyenne de leurs élèves évalués. '
          'La comparaison est indicative : toutes les classes n\'ont pas les '
          'mêmes matières ni le même niveau.',
          style: TextStyle(color: CouleursGesco.gris),
        ),
      ),
      _TableauClasses(resumes: resumes),
    ];
  }
}

// ----------------------------------------------------------------- Synthèse

class _Synthese extends StatelessWidget {
  const _Synthese({required this.stats});

  final StatsClasse stats;

  @override
  Widget build(BuildContext context) {
    Widget tuile(String cle, String libelle, String valeur) {
      return Carte(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(libelle, style: const TextStyle(color: CouleursGesco.gris, fontSize: 12)),
            const SizedBox(height: 4),
            Text(
              valeur,
              key: Key(cle),
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      );
    }

    final taux = stats.tauxReussiteCentiemes;
    final mentions = [
      for (final e in stats.repartitionMentions.entries)
        if (e.value > 0 && e.key != sansMention) '${e.key} : ${e.value}',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            tuile('stat_effectif', 'Effectif', '${stats.effectif}'),
            tuile('stat_evalues', 'Élèves évalués', '${stats.evalues}'),
            tuile('stat_moyenne', 'Moyenne de la classe', formaterCentiemes(stats.moyenneClasse)),
            tuile('stat_meilleure', 'Meilleure moyenne', formaterCentiemes(stats.meilleureMoyenne)),
            tuile('stat_faible', 'Moyenne la plus faible', formaterCentiemes(stats.plusFaibleMoyenne)),
            tuile(
              'stat_reussite',
              'Taux de réussite',
              taux == null ? '—' : '${formaterCentiemes(taux)} %',
            ),
            tuile(
              'stat_admis',
              'Admis / non admis',
              stats.seuilsApplicables ? '${stats.admis} / ${stats.nonAdmis}' : '—',
            ),
          ],
        ),
        if (mentions.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(
            key: const Key('repartition_mentions'),
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final m in mentions)
                Etiquette(m, couleur: CouleursGesco.bleu, fond: CouleursGesco.bleuClair),
            ],
          ),
        ],
      ],
    );
  }
}

// ------------------------------------------------------------ Tableaux

const double _largeurMin = 1000;

/// Cellule de largeur fixe (ou souple avec [souple]).
Widget _cellule(Widget enfant, {double largeur = 100, bool souple = false}) {
  final contenu = Padding(
    padding: const EdgeInsets.symmetric(horizontal: 6),
    child: Align(alignment: Alignment.centerLeft, child: enfant),
  );
  return souple ? Expanded(child: contenu) : SizedBox(width: largeur, child: contenu);
}

Widget _enTete(List<Widget> cellules) {
  return Container(
    padding: const EdgeInsets.symmetric(vertical: 10),
    decoration: const BoxDecoration(
      color: CouleursGesco.grisClair,
      border: Border(bottom: BorderSide(color: CouleursGesco.bordure)),
    ),
    child: Row(children: cellules),
  );
}

Widget _titre(String texte) =>
    Text(texte, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13));

/// Tableau défilant horizontalement quand la fenêtre est étroite.
Widget _tableau(List<Widget> lignes) {
  return Carte(
    child: LayoutBuilder(
      builder: (context, contraintes) {
        final largeur = math.max(contraintes.maxWidth, _largeurMin);
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(width: largeur, child: Column(children: lignes)),
        );
      },
    ),
  );
}

class _TableauEleves extends StatelessWidget {
  const _TableauEleves({
    required this.lignes,
    required this.config,
    required this.avecDecision,
    required this.echelleDepassable,
  });

  final List<LigneClassement> lignes;
  final ConfigResultats config;
  final bool avecDecision;

  /// Moyennes pouvant dépasser 20 (formule C) : aucun code couleur.
  final bool echelleDepassable;

  @override
  Widget build(BuildContext context) {
    return _tableau([
      _enTete([
        _cellule(_titre('Rang'), largeur: 150),
        _cellule(_titre('Matricule'), largeur: 110),
        _cellule(_titre('Élève'), souple: true),
        _cellule(_titre(avecDecision ? 'Moyenne' : 'Note'), largeur: 90),
        _cellule(_titre('Mention'), largeur: 130),
        if (avecDecision) _cellule(_titre('Décision'), largeur: 150),
        _cellule(_titre('Situation'), largeur: 170),
      ]),
      for (final l in lignes)
        _LigneEleve(
          ligne: l,
          config: config,
          avecDecision: avecDecision,
          echelleDepassable: echelleDepassable,
        ),
    ]);
  }
}

class _LigneEleve extends StatelessWidget {
  const _LigneEleve({
    required this.ligne,
    required this.config,
    required this.avecDecision,
    required this.echelleDepassable,
  });

  final LigneClassement ligne;
  final ConfigResultats config;
  final bool avecDecision;
  final bool echelleDepassable;

  @override
  Widget build(BuildContext context) {
    final e = ligne.eleve;
    final id = e.inscriptionId;
    final moyenne = ligne.moyenne;
    final couleur = moyenne == null
        ? CouleursGesco.gris
        : echelleDepassable
            ? CouleursGesco.texte
            : couleurNiveau(config.niveau(moyenne));
    final podium = ligne.rang != null && ligne.rang! <= 3;

    final situations = <Widget>[
      if (!e.actif)
        Etiquette(
          e.statut.libelle,
          key: Key('statut_$id'),
          couleur: CouleursGesco.gris,
          fond: CouleursGesco.grisClair,
        )
      else if (moyenne == null)
        Etiquette(
          'Sans note',
          key: Key('sans_moyenne_$id'),
          couleur: CouleursGesco.rouge,
          fond: CouleursGesco.rougeClair,
        )
      else if (ligne.incomplet)
        Etiquette(
          'Incomplet',
          key: Key('incomplet_$id'),
          couleur: CouleursGesco.orange,
          fond: CouleursGesco.orangeClair,
        ),
    ];

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: CouleursGesco.bordure)),
      ),
      child: Row(
        children: [
          _cellule(
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  ligne.rang == null ? '—' : formaterRang(ligne.rang!),
                  key: Key('rang_$id'),
                  style: TextStyle(
                    fontWeight: podium ? FontWeight.w800 : FontWeight.w500,
                    color: podium ? CouleursGesco.bleu : null,
                  ),
                ),
                if (ligne.exAequo) ...[
                  const SizedBox(width: 6),
                  Text(
                    'ex æquo',
                    key: Key('exaequo_$id'),
                    style: const TextStyle(fontSize: 11, color: CouleursGesco.gris),
                  ),
                ],
              ],
            ),
            largeur: 150,
          ),
          _cellule(Text(e.matricule, overflow: TextOverflow.ellipsis), largeur: 110),
          _cellule(
            Text(
              '${e.nom} ${e.prenom}',
              key: Key('nom_$id'),
              overflow: TextOverflow.ellipsis,
            ),
            souple: true,
          ),
          _cellule(
            Text(
              formaterCentiemes(moyenne),
              key: Key('moyenne_$id'),
              style: TextStyle(fontWeight: FontWeight.w700, color: couleur),
            ),
            largeur: 90,
          ),
          _cellule(Text(ligne.mention, key: Key('mention_$id')), largeur: 130),
          if (avecDecision)
            _cellule(Text(ligne.decision, key: Key('decision_$id')), largeur: 150),
          _cellule(
            Wrap(spacing: 6, runSpacing: 4, children: situations),
            largeur: 170,
          ),
        ],
      ),
    );
  }
}

class _TableauClasses extends StatelessWidget {
  const _TableauClasses({required this.resumes});

  final List<ResumeClasse> resumes;

  @override
  Widget build(BuildContext context) {
    return _tableau([
      _enTete([
        _cellule(_titre('Rang'), largeur: 110),
        _cellule(_titre('Classe'), souple: true),
        _cellule(_titre('Niveau'), largeur: 140),
        _cellule(_titre('Effectif'), largeur: 80),
        _cellule(_titre('Évalués'), largeur: 80),
        _cellule(_titre('Moyenne'), largeur: 90),
        _cellule(_titre('Meilleure'), largeur: 90),
        _cellule(_titre('Plus faible'), largeur: 90),
        _cellule(_titre('Réussite'), largeur: 100),
      ]),
      for (final r in resumes) _LigneClasse(resume: r),
    ]);
  }
}

class _LigneClasse extends StatelessWidget {
  const _LigneClasse({required this.resume});

  final ResumeClasse resume;

  @override
  Widget build(BuildContext context) {
    final id = resume.classe.classe.id;
    final s = resume.stats;
    final taux = s.tauxReussiteCentiemes;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: CouleursGesco.bordure)),
      ),
      child: Row(
        children: [
          _cellule(
            Text(
              resume.rang == null ? '—' : formaterRang(resume.rang!),
              key: Key('classe_rang_$id'),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            largeur: 110,
          ),
          _cellule(
            Text(resume.classe.classe.nom, key: Key('classe_nom_$id'), overflow: TextOverflow.ellipsis),
            souple: true,
          ),
          _cellule(Text(resume.classe.classe.libelleNiveau, overflow: TextOverflow.ellipsis), largeur: 140),
          _cellule(Text('${s.effectif}', key: Key('classe_effectif_$id')), largeur: 80),
          _cellule(Text('${s.evalues}', key: Key('classe_evalues_$id')), largeur: 80),
          _cellule(
            Text(
              formaterCentiemes(s.moyenneClasse),
              key: Key('classe_moyenne_$id'),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            largeur: 90,
          ),
          _cellule(Text(formaterCentiemes(s.meilleureMoyenne)), largeur: 90),
          _cellule(Text(formaterCentiemes(s.plusFaibleMoyenne)), largeur: 90),
          _cellule(
            Text(
              taux == null ? '—' : '${formaterCentiemes(taux)} %',
              key: Key('classe_reussite_$id'),
            ),
            largeur: 100,
          ),
        ],
      ),
    );
  }
}
