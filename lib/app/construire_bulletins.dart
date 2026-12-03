/// Construction des bulletins d'une classe à partir des résultats calculés.
library;

import '../data/depots/appreciation_depot.dart';
import '../data/modeles_donnees.dart';
import '../documents/modele_bulletin.dart';
import '../domain/arrondi.dart';
import '../domain/calendrier.dart';
import '../domain/modeles.dart';
import '../domain/moteur_resultats.dart';
import '../domain/periodes.dart';
import 'appreciations_classe.dart';
import 'calcul_classe.dart';

/// Bulletins des élèves d'une classe pour une période.
///
/// - [type] : mensuel, périodique (trimestre, semestre, séquence) ou annuel ;
///   le bulletin annuel ajoute le récapitulatif de chaque période.
/// - [inscriptions] : si fourni, seuls ces élèves sont édités (dans l'ordre de
///   la classe) ; sinon tous les élèves qui suivent la classe. Les élèves
///   partis ne reçoivent un bulletin que s'ils sont demandés explicitement.
/// - [fiches] : fiches complètes (photo, lieu de naissance) par identifiant
///   d'élève ; facultatives.
/// - [appreciationsAuto] : quand une appréciation (générale ou d'une matière)
///   n'a pas été saisie, la rédiger d'après les notes et le classement. Une
///   appréciation saisie par l'utilisateur n'est jamais remplacée.
List<Bulletin> construireBulletins({
  required CalculClasse calcul,
  required Portee portee,
  required String periodeLibelle,
  required TypeBulletin type,
  required Etablissement etablissement,
  required String anneeLibelle,
  Map<int, AppreciationEleve> appreciations = const {},
  Map<int, Map<int, String>> appreciationsMatieres = const {},
  Map<int, Eleve> fiches = const {},
  Set<int>? inscriptions,
  DateTime? dateEdition,
  bool appreciationsAuto = false,
}) {
  final auto = appreciationsAuto
      ? genererAppreciations(calcul, portee)
      : const AppreciationsGenerees();
  final resultats = {for (final r in calcul.resultats(portee)) r.inscriptionId: r};
  final stats = calcul.stats(portee);
  final classe = calcul.classe.classe;

  // Par matière : note et rang de chaque élève, moyenne / min / max de la classe.
  final parMatiere = <int, Map<int, ResultatMatiere>>{};
  final statsMatiere = <int, (int?, int?, int?)>{};
  for (final m in calcul.matieres) {
    final liste = calcul.moteur.classementMatiere(m.id, portee);
    parMatiere[m.id] = {for (final r in liste) r.inscriptionId: r};
    final actifs = {for (final e in calcul.eleves) if (e.actif) e.inscriptionId};
    final notes = [
      for (final r in liste)
        if (r.note != null && actifs.contains(r.inscriptionId)) r.note!,
    ];
    if (notes.isEmpty) {
      statsMatiere[m.id] = (null, null, null);
    } else {
      final somme = notes.fold(0, (a, b) => a + b);
      statsMatiere[m.id] = (
        divisionArrondie(somme, notes.length),
        notes.reduce((a, b) => a < b ? a : b),
        notes.reduce((a, b) => a > b ? a : b),
      );
    }
  }

  // Élèves classés (base du « rang sur N ») et rangs partagés.
  final classes = [
    for (final e in calcul.eleves)
      if (resultats[e.inscriptionId]?.rang != null) resultats[e.inscriptionId]!,
  ];
  final effectif = classes.length;
  final partages = <int, int>{};
  for (final r in classes) {
    partages[r.rang!] = (partages[r.rang!] ?? 0) + 1;
  }

  // Récapitulatif par période (bulletin annuel).
  final resultatsPeriodes = <PeriodeScolaire, Map<int, ResultatEleve>>{};
  if (type == TypeBulletin.annuel) {
    for (final p in calcul.calendrier.periodes) {
      resultatsPeriodes[p] = {
        for (final r in calcul.resultats(Portee.periode(p))) r.inscriptionId: r,
      };
    }
  }

  // Récapitulatif d'un semestre à compositions : la moyenne de chaque mois qui
  // entre dans son calcul (la composition en fait partie), pour que l'élève et
  // sa famille puissent vérifier la moyenne du semestre.
  final periodeChoisie = portee.periodeChoisie;
  final recapMois = <String, Map<int, ResultatEleve>>{};
  if (type == TypeBulletin.periodique &&
      periodeChoisie != null &&
      periodeChoisie.moisCompo != null) {
    for (final m in moisScolaires) {
      if (!periodeChoisie.mois.contains(m)) continue;
      recapMois[calcul.calendrier.libelleDuMois(m)] = {
        for (final r in calcul.resultats(Portee.mois(m))) r.inscriptionId: r,
      };
    }
  }
  final recap = type == TypeBulletin.annuel
      ? {for (final entree in resultatsPeriodes.entries) entree.key.libelle: entree.value}
      : recapMois;

  // « Modèle Guinée » : colonnes de détail (un mois, une période) d'un bulletin
  // de semestre ou annuel. Les bulletins mensuels et de composition n'en ont pas.
  final calendrier = calcul.calendrier;
  final specs = <_SpecColonne>[];
  if (type == TypeBulletin.annuel) {
    for (final p in calendrier.periodes) {
      specs.add(_SpecColonne(
        titre: p.libelle,
        portee: Portee.periode(p),
        mois: p.mois.length == 1 ? p.mois.first : null,
      ));
    }
  } else if (type == TypeBulletin.periodique &&
      periodeChoisie != null &&
      calendrier.methode != MethodeCalcul.compositions) {
    for (final m in moisScolaires) {
      if (!periodeChoisie.mois.contains(m)) continue;
      final n = calendrier.numeroCompo(m);
      specs.add(_SpecColonne(
        titre: n == null ? libelleMoisCourt(m) : 'Compo $n\n(${libelleMoisCourt(m)})',
        portee: Portee.mois(m),
        mois: m,
      ));
    }
  }
  final resultatsColonnes = [
    for (final c in specs) {for (final r in calcul.resultats(c.portee)) r.inscriptionId: r},
  ];
  final matieresColonnes = [
    for (final c in specs)
      {
        for (final m in calcul.matieres)
          m.id: {for (final r in calcul.moteur.classementMatiere(m.id, c.portee)) r.inscriptionId: r},
      },
  ];

  // Coefficient de chaque matière pour cette étendue : celui du dernier mois qui
  // a des données (un coefficient peut changer en cours d'année, chaque mois
  // garde le sien), et un indicateur quand il a changé pendant l'étendue.
  final moisEtendue = calendrier.moisDe(portee);
  ({int coefficient, bool facultative, bool varie}) coefficientDe(MatiereClasse m) {
    final avecDonnees = [
      for (final mois in moisEtendue)
        if (calcul.donnees.any((d) => d.saisie(m.id, mois) != null)) mois,
    ];
    final mois = avecDonnees.isEmpty ? moisEtendue : avecDonnees;
    final h = m.versCoef().historique;
    final v = h.auMois(mois.last);
    return (
      coefficient: v.coefficient,
      facultative: v.facultative,
      varie: !h.constantSur(mois),
    );
  }

  final coefficients = {for (final m in calcul.matieres) m.id: coefficientDe(m)};

  // Une matière archivée sur toute l'étendue du bulletin n'y figure plus ; si
  // elle était encore active un des mois de l'étendue, elle y figure avec ses
  // notes (les bulletins des mois d'avant l'archivage ne changent pas).
  final matieresAffichees = [
    for (final m in calcul.matieres)
      if (!m.versCoef().historique.archiveeSur(moisEtendue)) m,
  ];

  // Mois dont on lit les statuts ABS / DISP pour la colonne « NOTES ».
  final moisNotes = portee.moisChoisi ??
      (periodeChoisie != null && periodeChoisie.mois.length == 1 ? periodeChoisie.mois.first : null);
  final donneesParInscription = {for (final d in calcul.donnees) d.inscriptionId: d};
  String statut(int inscriptionId, int matiereId, int? mois) {
    if (mois == null) return '';
    return switch (donneesParInscription[inscriptionId]?.saisie(matiereId, mois)?.etat) {
      EtatNote.absent => statutAbsent,
      EtatNote.dispense => statutDispense,
      _ => '',
    };
  }

  int? numeroPeriode;
  if (type == TypeBulletin.periodique && periodeChoisie != null) {
    final i = calendrier.periodes.indexWhere((p) => p.cle == periodeChoisie.cle);
    if (i >= 0) numeroPeriode = i + 1;
  }

  final retenus = [
    for (final e in calcul.eleves)
      if (inscriptions != null ? inscriptions.contains(e.inscriptionId) : e.actif) e,
  ];

  return [
    for (final e in retenus)
      () {
        final r = resultats[e.inscriptionId]!;
        final fiche = fiches[e.eleveId];
        final avis = appreciations[e.inscriptionId];
        final avisAuto = auto.matieres[e.inscriptionId];
        return Bulletin(
          type: type,
          periodeLibelle: periodeLibelle,
          anneeLibelle: anneeLibelle,
          etablissementNom: etablissement.nom,
          adresse: etablissement.adresse,
          telephone: etablissement.telephone,
          email: etablissement.email,
          devise: etablissement.devise,
          infosAdmin: etablissement.infosAdmin,
          directeur: etablissement.directeur,
          logo: etablissement.logo,
          signature: etablissement.signatureDirecteur,
          cachet: etablissement.cachet,
          classeNom: classe.nom,
          niveau: classe.libelleNiveau,
          eleveNom: e.nom,
          elevePrenom: e.prenom,
          matricule: e.matricule,
          sexe: e.sexe,
          dateNaissance: e.dateNaissance ?? fiche?.dateNaissance,
          lieuNaissance: fiche?.lieuNaissance ?? '',
          photo: fiche?.photo,
          lignes: [
            for (final m in matieresAffichees)
              LigneBulletin(
                matiere: m.nom,
                coefficient: coefficients[m.id]!.coefficient,
                coefficientVarie: coefficients[m.id]!.varie,
                statut: parMatiere[m.id]![e.inscriptionId]?.note == null
                    ? statut(e.inscriptionId, m.id, moisNotes)
                    : '',
                detail: [
                  for (var k = 0; k < specs.length; k++)
                    CelluleNote(
                      note: matieresColonnes[k][m.id]?[e.inscriptionId]?.note,
                      statut: matieresColonnes[k][m.id]?[e.inscriptionId]?.note == null
                          ? statut(e.inscriptionId, m.id, specs[k].mois)
                          : '',
                    ),
                ],
                note: parMatiere[m.id]![e.inscriptionId]?.note,
                rang: parMatiere[m.id]![e.inscriptionId]?.rang,
                moyenneClasse: statsMatiere[m.id]!.$1,
                minClasse: statsMatiere[m.id]!.$2,
                maxClasse: statsMatiere[m.id]!.$3,
                appreciation: _premierNonVide(
                  appreciationsMatieres[e.inscriptionId]?[m.id],
                  avisAuto?[m.id],
                ),
                facultative: coefficients[m.id]!.facultative,
              ),
          ],
          moyenne: r.moyenne,
          rang: r.rang,
          exAequo: r.rang != null && (partages[r.rang!] ?? 0) > 1,
          effectif: effectif,
          moyenneClasse: stats.moyenneClasse,
          meilleureMoyenne: stats.meilleureMoyenne,
          plusFaibleMoyenne: stats.plusFaibleMoyenne,
          mention: r.mention,
          decision: r.decision,
          incomplet: r.incomplet,
          horsEchelle: calcul.echelleDepassable(portee),
          appreciation: _premierNonVide(avis?.appreciation, auto.generales[e.inscriptionId]),
          decisionConseil: avis?.decision ?? '',
          periodes: [
            for (final entree in recap.entries)
              ResumePeriode(
                libelle: entree.key,
                moyenne: entree.value[e.inscriptionId]?.moyenne,
                rang: entree.value[e.inscriptionId]?.rang,
              ),
          ],
          recapitulatifFinal: type == TypeBulletin.annuel ? 'Année' : periodeLibelle,
          dateEdition: dateEdition,
          ministere: etablissement.ministere,
          ire: etablissement.ire,
          depDce: etablissement.depDce,
          ville: etablissement.ville,
          drapeau: etablissement.drapeau,
          titreSignataire: etablissement.titreSignataire,
          couleurTableau: etablissement.couleurTableau,
          ponderee: calendrier.ponderee,
          colonnes: [
            for (var k = 0; k < specs.length; k++)
              ColonneBulletin(
                titre: specs[k].titre,
                moyenne: resultatsColonnes[k][e.inscriptionId]?.moyenne,
                rang: resultatsColonnes[k][e.inscriptionId]?.rang,
              ),
          ],
          numeroPeriode: numeroPeriode,
          methode: calendrier.methode,
        );
      }(),
  ];
}

/// Une colonne de détail d'un bulletin : son titre, son étendue et, quand elle
/// correspond à un seul mois, ce mois (pour retrouver les absences).
class _SpecColonne {
  const _SpecColonne({required this.titre, required this.portee, this.mois});

  final String titre;
  final Portee portee;
  final int? mois;
}

/// Première valeur non vide (la saisie de l'utilisateur d'abord).
String _premierNonVide(String? saisie, String? generee) {
  if (saisie != null && saisie.trim().isNotEmpty) return saisie;
  return generee ?? '';
}
