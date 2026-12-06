/// Moteur de calcul des moyennes, rangs, mentions et décisions.
///
/// Règles (détaillées dans docs/REGLES_DE_CALCUL.md) :
/// - moyenne d'un mois = somme(note x coefficient) / somme(coefficients), sur
///   les seules matières ayant une note chiffrée ;
/// - une note non saisie, absente ou dispensée n'est JAMAIS comptée comme zéro ;
/// - chaque moyenne publiée est arrondie à 2 décimales (demi vers le haut) ;
///   les moyennes de niveau supérieur sont calculées à partir des moyennes
///   publiées du niveau inférieur (vérifiable à la main sur les documents) ;
/// - période (trimestre, semestre, séquence) = moyenne des moyennes
///   mensuelles disponibles de ses mois ; année = moyenne des moyennes de
///   périodes disponibles ;
/// - période avec composition (semestres du collège et du lycée), selon la
///   formule choisie pour l'année ([FormuleSemestre]) :
///   A : (poids × composition + moyenne des autres mois) ÷ (poids + 1), la
///   moyenne des autres mois étant arrondie avant d'être combinée ;
///   B : (poids × composition + somme des autres mois) ÷ (poids + nombre
///   d'autres mois) ; reste sur 20 ;
///   C : (poids × composition + somme des autres mois) ÷ (poids + 1) ; peut
///   dépasser 20, n'est jamais tronquée, et ne reçoit ni mention, ni décision
///   (voir [MoteurResultats.echelleDepassable]) ;
/// - compositions (maternelle, primaire) : chaque composition est un mois ;
///   la note finale est la moyenne des moyennes des compositions ;
/// - avec un calendrier « moyenne simple » ([Calendrier.ponderee] faux), les
///   coefficients sont ignorés : chaque matière notée compte pour 1 ;
/// - les matières facultatives ne comptent pas dans les moyennes générales ;
/// - le coefficient d'une matière (et son caractère facultatif) est celui du
///   **mois concerné** : un changement en cours d'année ne modifie pas les
///   mois déjà calculés (voir `historique_coefficients.dart`) ;
/// - formules de l'administrateur ([Calendrier.formules]) : quand le calendrier
///   du cycle en contient, la moyenne d'une période et celle de l'année sont
///   calculées par ces formules, **à la place** du modèle ci-dessus (voir
///   `formules_calcul.dart`). Une note utilisée par la formule qui manque donne
///   « pas de moyenne » (jamais zéro), sauf dans moy(), somme(), min() et max() ;
/// - rang : classement par moyenne décroissante, ex æquo = même rang
///   (1, 1, 3 ...).
library;

import 'arrondi.dart';
import 'calendrier.dart';
import 'formules_calcul.dart';
import 'modeles.dart';
import 'periodes.dart';

/// Résultat d'un élève pour une période (mois, trimestre ou année).
class ResultatEleve {
  const ResultatEleve({
    required this.inscriptionId,
    required this.moyenne,
    required this.rang,
    required this.mention,
    required this.decision,
    required this.incomplet,
  });

  final int inscriptionId;

  /// Moyenne en centièmes, ou null si aucune note chiffrée n'existe.
  final int? moyenne;

  /// Rang (1 = premier), ou null si l'élève n'a pas de moyenne.
  final int? rang;

  /// Mention (chaîne vide si aucune ou si pas de moyenne).
  final String mention;

  /// Décision (chaîne vide si pas de moyenne).
  final String decision;

  /// Vrai s'il manque des notes (matière non saisie ou absent, mois sans
  /// moyenne...). Le résultat est calculé sur les données disponibles.
  final bool incomplet;
}

/// Note et rang d'un élève dans une matière (classement par matière).
class ResultatMatiere {
  const ResultatMatiere({
    required this.inscriptionId,
    required this.note,
    required this.rang,
  });

  final int inscriptionId;

  /// Note sur 20 en centièmes, ou null si l'élève n'a pas de note chiffrée.
  final int? note;

  /// Rang dans la matière (1 = premier), ou null sans note.
  final int? rang;
}

/// Calcule les rangs avec ex æquo (classement « olympique » : 1, 1, 3).
/// Les élèves sans moyenne (valeur null) n'ont pas de rang.
Map<int, int> calculerRangs(Map<int, int?> moyennes) {
  final valides = <MapEntry<int, int>>[
    for (final entree in moyennes.entries)
      if (entree.value != null) MapEntry(entree.key, entree.value!),
  ];
  valides.sort((a, b) {
    final comparaison = b.value.compareTo(a.value);
    return comparaison != 0 ? comparaison : a.key.compareTo(b.key);
  });

  final rangs = <int, int>{};
  int? precedente;
  var rangCourant = 0;
  for (var i = 0; i < valides.length; i++) {
    if (valides[i].value != precedente) {
      rangCourant = i + 1;
      precedente = valides[i].value;
    }
    rangs[valides[i].key] = rangCourant;
  }
  return rangs;
}

/// Vrai quand une moyenne de [portee] n'est pas sur 20 : formule C du semestre
/// ([FormuleSemestre.c]), pour un semestre (période avec composition) ou pour
/// l'année qui en contient un. Sert aux écrans qui n'ont pas de moteur sous la
/// main ; voir [MoteurResultats.echelleDepassable].
bool moyennesPeuventDepasserVingt(
  ConfigResultats config,
  Calendrier calendrier,
  Portee portee,
) {
  final formules = calendrier.formules;
  if (formules != null) {
    // Formules de l'administrateur : les bornes se calculent sur la formule.
    if (portee.estMois) return false;
    if (portee.estPeriode) {
      final periode = portee.periodeChoisie!;
      return calendrier.periodes.contains(periode) &&
          formules.periodePeutDepasserVingt(periode.versFormule);
    }
    return formules.anneePeutDepasserVingt(calendrier.periodesFormules);
  }
  if (config.formuleSemestre != FormuleSemestre.c || portee.estMois) return false;
  bool avecCompo(PeriodeScolaire p) => p.moisCompo != null && p.mois.contains(p.moisCompo);
  if (portee.estPeriode) return avecCompo(portee.periodeChoisie!);
  return calendrier.periodes.any(avecCompo);
}

/// Texte d'avertissement affiché quand les moyennes peuvent dépasser 20 : celui
/// de la formule C du semestre, ou celui des formules de l'administrateur.
String avertissementEchelle(Calendrier calendrier) => calendrier.formules != null
    ? FormulesCalcul.avertissementEchelle
    : FormuleSemestre.avertissementEchelle;

class MoteurResultats {
  MoteurResultats({
    required this.matieres,
    required this.eleves,
    this.config = ConfigResultats.defaut,
    this.calendrier = Calendrier.defaut,
  }) : assert(
          eleves.map((e) => e.inscriptionId).toSet().length == eleves.length,
          'Deux élèves ont le même identifiant d\'inscription.',
        );

  final List<MatiereCoef> matieres;
  final List<DonneesEleve> eleves;
  final ConfigResultats config;
  final Calendrier calendrier;

  /// Matières qui comptent dans la moyenne générale d'un mois : celles qui ne
  /// sont ni facultatives ni archivées **ce mois-là** (le caractère facultatif,
  /// l'archivage et le coefficient peuvent changer en cours d'année). Une matière
  /// archivée à partir d'un mois n'y est plus attendue : elle ne rend pas le mois
  /// « incomplet » ; les mois d'avant l'archivage ne changent pas.
  Iterable<MatiereCoef> _matieresComptees(int mois) =>
      matieres.where((m) => !m.facultativeAu(mois) && !m.archiveeAu(mois));

  /// Poids d'une matière dans la moyenne d'un mois : son coefficient **de ce
  /// mois**, ou 1 en moyenne simple (coefficients ignorés). Un coefficient
  /// modifié en cours d'année ne change donc jamais les mois déjà calculés.
  int _poids(MatiereCoef matiere, int mois) =>
      calendrier.ponderee ? matiere.coefficientAu(mois) : 1;

  // ---------------------------------------------------------------- Mois

  /// Note retenue pour une matière et un mois (centièmes) : la note chiffrée,
  /// 0 pour un absent si l'option « absence = zéro » est active, sinon null
  /// (non saisie, dispensé, ou absent ignoré).
  int? _valeur(DonneesEleve eleve, int matiereId, int mois) {
    final saisie = eleve.saisie(matiereId, mois);
    if (saisie == null) return null;
    if (saisie.estNumerique) return saisie.centiemes;
    if (saisie.etat == EtatNote.absent && config.absenceEgaleZero) return 0;
    return null;
  }

  /// Moyenne mensuelle (centièmes), ou null si aucune note chiffrée.
  int? moyenneMois(DonneesEleve eleve, int mois) {
    _verifierMois(mois);
    var somme = 0;
    var coefficients = 0;
    for (final matiere in _matieresComptees(mois)) {
      final valeur = _valeur(eleve, matiere.id, mois);
      if (valeur != null) {
        final poids = _poids(matiere, mois);
        somme += valeur * poids;
        coefficients += poids;
      }
    }
    if (coefficients == 0) return null;
    return divisionArrondie(somme, coefficients);
  }

  /// Vrai s'il manque une note (non saisie, ou absent quand l'absence ne
  /// compte pas pour zéro) pour au moins une matière. Une matière
  /// « dispensé » n'est pas un manque.
  bool moisIncomplet(DonneesEleve eleve, int mois) {
    _verifierMois(mois);
    for (final matiere in _matieresComptees(mois)) {
      final saisie = eleve.saisie(matiere.id, mois);
      if (saisie == null) return true;
      if (saisie.etat == EtatNote.absent && !config.absenceEgaleZero) return true;
    }
    return false;
  }

  /// Formules de l'administrateur qui s'appliquent à [periode] ; null quand la
  /// période suit le modèle GESCO (pas de formules, ou séquence).
  FormulesCalcul? _formulesDe(PeriodeScolaire periode) {
    final formules = calendrier.formules;
    if (formules == null) return null;
    return calendrier.periodes.contains(periode) ? formules : null;
  }

  // ------------------------------------------------- Périodes et année

  /// Moyenne sur une étendue (mois, période, séquence ou année).
  int? moyenne(DonneesEleve eleve, Portee portee) {
    if (portee.estMois) return moyenneMois(eleve, portee.moisChoisi!);
    if (portee.estPeriode) return _moyennePeriode(eleve, portee.periodeChoisie!);
    final parPeriode = [
      for (final p in calendrier.periodes) moyenne(eleve, Portee.periode(p)),
    ];
    final formules = calendrier.formules;
    if (formules != null) return formules.evaluerAnnee(parPeriode);
    return _moyenneDes(parPeriode);
  }

  /// Moyenne d'une période : moyenne de ses mois, ou, quand elle a une
  /// composition, (poids × composition + moyenne des autres mois) ÷ (poids + 1).
  int? _moyennePeriode(DonneesEleve eleve, PeriodeScolaire periode) {
    final formules = _formulesDe(periode);
    if (formules != null) {
      return formules.evaluerPeriode(
        periode.versFormule,
        (mois) => moyenneMois(eleve, mois),
      );
    }
    final compo = periode.moisCompo;
    if (compo == null || !periode.mois.contains(compo)) {
      return _moyenneDes([for (final mois in periode.mois) moyenneMois(eleve, mois)]);
    }
    return _combinerCompo(
      moyenneMois(eleve, compo),
      [for (final mois in periode.mois) if (mois != compo) moyenneMois(eleve, mois)],
      periode.poidsCompo,
    );
  }

  /// Moyenne des mois d'une période avec composition, sans la composition
  /// (octobre, novembre et décembre pour le semestre 1), arrondie. Null si
  /// la période n'a pas de composition ou si aucun de ces mois n'a de moyenne.
  int? moyenneMoisHorsCompo(DonneesEleve eleve, PeriodeScolaire periode) {
    final compo = periode.moisCompo;
    if (compo == null) return null;
    final valeurs = <int>[];
    for (final mois in periode.mois) {
      if (mois == compo) continue;
      final m = moyenneMois(eleve, mois);
      if (m != null) valeurs.add(m);
    }
    return _moyenneDe(valeurs);
  }

  /// Combine la composition et les autres mois selon la formule de l'année.
  ///
  /// Formules A et B : une partie absente est ignorée (le résultat reste
  /// calculé, et signalé incomplet ailleurs ; jamais comptée pour zéro) ; avec
  /// « période complète exigée », il n'y a pas de moyenne. En B, les parties
  /// présentes sont pondérées (poids pour la composition, 1 pour chaque autre
  /// mois) : avec tous les mois, c'est ÷ 5 au semestre 1 et ÷ 6 au semestre 2.
  ///
  /// Formule C : le diviseur est fixe, donc une partie absente reviendrait à la
  /// compter pour zéro. Il n'y a de moyenne que si la composition et tous les
  /// autres mois en ont une.
  int? _combinerCompo(int? compo, List<int?> autres, int poids) {
    final presents = [for (final v in autres) if (v != null) v];
    final complet = compo != null && presents.length == autres.length;
    if ((config.exigerPeriodeComplete || config.formuleSemestre == FormuleSemestre.c) &&
        !complet) {
      return null;
    }
    final somme = presents.fold(0, (a, b) => a + b);
    switch (config.formuleSemestre) {
      case FormuleSemestre.a:
        final moyenneAutres = _moyenneDe(presents);
        if (compo != null && moyenneAutres != null) {
          return divisionArrondie(poids * compo + moyenneAutres, poids + 1);
        }
        return compo ?? moyenneAutres;
      case FormuleSemestre.b:
        if (compo != null && presents.isNotEmpty) {
          return divisionArrondie(poids * compo + somme, poids + presents.length);
        }
        return compo ?? _moyenneDe(presents);
      case FormuleSemestre.c:
        // Sans autre mois, il n'y a rien à additionner : la composition seule.
        if (presents.isEmpty) return compo;
        return divisionArrondie(poids * compo! + somme, poids + 1);
    }
  }

  /// Vrai quand une moyenne de [portee] n'est pas sur 20 : formule C, pour un
  /// semestre (période avec composition) ou pour l'année qui en contient un.
  /// Pour ces étendues, GESCO ne tronque rien et n'applique ni mention, ni
  /// décision, ni seuil d'admission, ni code couleur : ces seuils sont définis
  /// pour des moyennes sur 20.
  bool echelleDepassable(Portee portee) =>
      moyennesPeuventDepasserVingt(config, calendrier, portee);

  /// Vrai s'il manque des notes dans l'étendue : un mois sans moyenne ou
  /// incomplet, ou une période incomplète pour l'année.
  bool incomplet(DonneesEleve eleve, Portee portee) {
    if (portee.estMois) return moisIncomplet(eleve, portee.moisChoisi!);
    if (portee.estPeriode) {
      final periode = portee.periodeChoisie!;
      // Avec une formule, seuls les mois qu'elle utilise comptent.
      final formules = _formulesDe(periode);
      final mois = formules == null
          ? periode.mois
          : formules.moisUtilises(periode.versFormule).toList();
      return mois.any(
        (m) => moyenneMois(eleve, m) == null || moisIncomplet(eleve, m),
      );
    }
    final periodes = calendrier.periodes;
    final utilisees = calendrier.formules?.periodesUtilisees(periodes.length);
    for (var i = 0; i < periodes.length; i++) {
      if (utilisees != null && !utilisees.contains(i)) continue;
      final portePeriode = Portee.periode(periodes[i]);
      if (moyenne(eleve, portePeriode) == null || incomplet(eleve, portePeriode)) {
        return true;
      }
    }
    return false;
  }

  /// Note d'une matière sur une étendue : moyenne de ses notes mensuelles
  /// chiffrées (période), ou moyenne de ses notes de période (année). Null
  /// s'il n'y en a aucune.
  int? noteMatiere(DonneesEleve eleve, int matiereId, Portee portee) {
    if (portee.estMois) {
      _verifierMois(portee.moisChoisi!);
      return _valeur(eleve, matiereId, portee.moisChoisi!);
    }
    if (portee.estPeriode) {
      final periode = portee.periodeChoisie!;
      final formules = _formulesDe(periode);
      if (formules != null) {
        return formules.evaluerPeriode(
          periode.versFormule,
          (mois) => _valeur(eleve, matiereId, mois),
        );
      }
      final compo = periode.moisCompo;
      if (compo == null || !periode.mois.contains(compo)) {
        return _moyenneDes([
          for (final mois in periode.mois) _valeur(eleve, matiereId, mois),
        ]);
      }
      return _combinerCompo(
        _valeur(eleve, matiereId, compo),
        [
          for (final mois in periode.mois)
            if (mois != compo) _valeur(eleve, matiereId, mois),
        ],
        periode.poidsCompo,
      );
    }
    final parPeriode = [
      for (final p in calendrier.periodes)
        noteMatiere(eleve, matiereId, Portee.periode(p)),
    ];
    final formulesAnnee = calendrier.formules;
    if (formulesAnnee != null) return formulesAnnee.evaluerAnnee(parPeriode);
    return _moyenneDes(parPeriode);
  }

  /// Résultats de toute la classe sur une étendue (moyenne, rang, mention,
  /// décision). Les décisions « année » ne s'appliquent qu'à l'année entière.
  List<ResultatEleve> resultats(Portee portee) {
    if (portee.estMois) _verifierMois(portee.moisChoisi!);
    return _construire(
      moyenne: (e) => moyenne(e, portee),
      incomplet: (e) => incomplet(e, portee),
      annuel: portee.annuelle,
      seuilsApplicables: !echelleDepassable(portee),
    );
  }

  /// Classement des élèves dans une matière sur une étendue (élèves actifs
  /// seulement : un élève parti garde sa note mais n'a pas de rang).
  List<ResultatMatiere> classementMatiere(int matiereId, Portee portee) {
    if (!matieres.any((m) => m.id == matiereId)) {
      throw ArgumentError.value(matiereId, 'matiereId', 'matière inconnue');
    }
    final notes = <int, int?>{
      for (final e in eleves) e.inscriptionId: noteMatiere(e, matiereId, portee),
    };
    // Comme pour la moyenne générale, les élèves partis ou ayant abandonné ne
    // sont pas classés.
    final rangs = calculerRangs({
      for (final e in eleves)
        if (e.actif) e.inscriptionId: notes[e.inscriptionId],
    });
    return [
      for (final e in eleves)
        ResultatMatiere(
          inscriptionId: e.inscriptionId,
          note: notes[e.inscriptionId],
          rang: rangs[e.inscriptionId],
        ),
    ];
  }

  // ---------------------------- Raccourcis (trimestres, numérotés à partir de 1)

  PeriodeScolaire _periodeNumero(int numero) {
    if (numero < 1 || numero > calendrier.periodes.length) {
      throw ArgumentError.value(
        numero,
        'trimestre',
        'doit être entre 1 et ${calendrier.periodes.length}',
      );
    }
    return calendrier.periodes[numero - 1];
  }

  /// Moyenne de la période numéro [trimestre] (1 = première période).
  int? moyenneTrimestre(DonneesEleve eleve, int trimestre) =>
      moyenne(eleve, Portee.periode(_periodeNumero(trimestre)));

  bool trimestreIncomplet(DonneesEleve eleve, int trimestre) =>
      incomplet(eleve, Portee.periode(_periodeNumero(trimestre)));

  int? noteMatiereTrimestre(DonneesEleve eleve, int matiereId, int trimestre) =>
      noteMatiere(eleve, matiereId, Portee.periode(_periodeNumero(trimestre)));

  int? moyenneAnnuelle(DonneesEleve eleve) => moyenne(eleve, const Portee.annee());

  bool anneeIncomplete(DonneesEleve eleve) =>
      incomplet(eleve, const Portee.annee());

  List<ResultatEleve> resultatsMois(int mois) => resultats(Portee.mois(mois));

  List<ResultatEleve> resultatsTrimestre(int trimestre) =>
      resultats(Portee.periode(_periodeNumero(trimestre)));

  List<ResultatEleve> resultatsAnnee() => resultats(const Portee.annee());

  List<ResultatEleve> _construire({
    required int? Function(DonneesEleve) moyenne,
    required bool Function(DonneesEleve) incomplet,
    required bool annuel,
    required bool seuilsApplicables,
  }) {
    final moyennes = <int, int?>{
      for (final e in eleves) e.inscriptionId: moyenne(e),
    };
    // Les élèves partis ou ayant abandonné ne sont pas classés et ne
    // décalent pas le rang des autres.
    final rangs = calculerRangs({
      for (final e in eleves)
        if (e.actif) e.inscriptionId: moyennes[e.inscriptionId],
    });

    return [
      for (final e in eleves)
        _resultat(
          e,
          moyennes[e.inscriptionId],
          rangs[e.inscriptionId],
          incomplet(e),
          annuel: annuel,
          seuilsApplicables: seuilsApplicables,
        ),
    ];
  }

  ResultatEleve _resultat(
    DonneesEleve eleve,
    int? moyenne,
    int? rang,
    bool incomplet, {
    required bool annuel,
    required bool seuilsApplicables,
  }) {
    return ResultatEleve(
      inscriptionId: eleve.inscriptionId,
      moyenne: moyenne,
      rang: rang,
      // Moyenne qui peut dépasser 20 (formule C) : aucun seuil n'est appliqué.
      mention: moyenne == null || !seuilsApplicables ? '' : config.mention(moyenne),
      decision: moyenne == null || !seuilsApplicables
          ? ''
          : (annuel
              ? config.decisionAnnee(moyenne)
              : config.decisionPeriode(moyenne)),
      incomplet: incomplet,
    );
  }

  // ------------------------------------------------------------ Utilitaires

  static int? _moyenneDe(List<int> valeurs) {
    if (valeurs.isEmpty) return null;
    final somme = valeurs.fold(0, (a, b) => a + b);
    return divisionArrondie(somme, valeurs.length);
  }

  /// Moyenne des valeurs disponibles ; avec l'option « période complète »,
  /// null dès qu'une valeur manque.
  int? _moyenneDes(List<int?> valeurs) {
    if (config.exigerPeriodeComplete && valeurs.any((v) => v == null)) return null;
    return _moyenneDe([for (final v in valeurs) if (v != null) v]);
  }

  static void _verifierMois(int mois) {
    if (!moisScolaires.contains(mois)) {
      throw ArgumentError.value(
        mois,
        'mois',
        'hors année scolaire (octobre à juin)',
      );
    }
  }
}
