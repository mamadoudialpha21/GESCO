/// Contenu d'un bulletin scolaire, indépendant de sa mise en page.
///
/// Ces classes ne contiennent que des données prêtes à imprimer : les calculs
/// (moyennes, rangs, mentions) sont faits en amont, par le moteur de résultats.
library;

import 'dart:typed_data';

import '../domain/arrondi.dart' show formaterCentiemes;
import '../domain/calendrier.dart' show MethodeCalcul;

/// Nature du bulletin.
enum TypeBulletin {
  mensuel('Bulletin du mois de'),
  periodique('Bulletin du'),
  annuel('Bulletin annuel');

  const TypeBulletin(this.prefixe);

  final String prefixe;
}

/// Texte imprimé à la place d'une note absente : « ABS » (absent) ou « DISP »
/// (dispensé). Une note simplement non saisie reste vide : jamais « 0 ».
const String statutAbsent = 'ABS';
const String statutDispense = 'DISP';

/// Note d'une colonne de détail (un mois, une composition, un semestre...).
class CelluleNote {
  const CelluleNote({this.note, this.statut = ''});

  /// Note sur 20 en centièmes, ou null.
  final int? note;

  /// [statutAbsent], [statutDispense] ou chaîne vide.
  final String statut;
}

/// Une colonne de détail du bulletin « Modèle Guinée » (semestre, annuel) :
/// son titre et, au pied, la moyenne et le rang de l'élève sur cette colonne.
class ColonneBulletin {
  const ColonneBulletin({
    required this.titre,
    this.moyenne,
    this.rang,
  });

  /// « Octobre », « Compo 1 », « Semestre 1 »...
  final String titre;
  final int? moyenne;
  final int? rang;
}

/// Une matière du bulletin.
class LigneBulletin {
  const LigneBulletin({
    required this.matiere,
    required this.coefficient,
    this.statut = '',
    this.detail = const [],
    this.note,
    this.rang,
    this.moyenneClasse,
    this.minClasse,
    this.maxClasse,
    this.appreciation = '',
    this.facultative = false,
    this.enseignant = '',
    this.coefficientVarie = false,
  });

  final String matiere;

  /// Coefficient en centièmes (400 = coefficient 4). Pour une étendue de
  /// plusieurs mois, c'est celui du dernier mois noté ; voir [coefficientVarie].
  final int coefficient;

  /// Vrai si le coefficient (ou le caractère facultatif) de la matière a changé
  /// pendant les mois couverts par ce bulletin : chaque mois a alors été calculé
  /// avec le coefficient en vigueur ce mois-là, et [coefficient] n'est que
  /// celui du dernier mois noté.
  final bool coefficientVarie;

  /// [statutAbsent] ou [statutDispense] quand l'élève n'a pas de note parce
  /// qu'il était absent ou dispensé ; vide sinon.
  final String statut;

  /// Notes de la matière dans chacune des [Bulletin.colonnes] (même ordre) ;
  /// vide pour les bulletins sans détail (mensuel, composition).
  final List<CelluleNote> detail;

  /// Note sur 20 en centièmes (1450 = 14,50), null si l'élève n'a pas de note.
  final int? note;

  /// Rang de l'élève dans la matière (ex æquo possibles), null s'il n'est pas
  /// classé dans cette matière.
  final int? rang;

  /// Moyenne de la classe dans la matière, en centièmes.
  final int? moyenneClasse;
  final int? minClasse;
  final int? maxClasse;
  final String appreciation;

  /// Matière facultative : sa note est affichée mais ne compte pas dans la
  /// moyenne générale.
  final bool facultative;
  final String enseignant;
}

/// Moyenne d'une période, pour le récapitulatif du bulletin annuel.
class ResumePeriode {
  const ResumePeriode({
    required this.libelle,
    required this.moyenne,
    required this.rang,
  });

  final String libelle;
  final int? moyenne;
  final int? rang;
}

/// Un bulletin complet pour un élève et une période.
class Bulletin {
  const Bulletin({
    required this.type,
    required this.periodeLibelle,
    required this.anneeLibelle,
    required this.etablissementNom,
    this.adresse = '',
    this.telephone = '',
    this.email = '',
    this.devise = '',
    this.infosAdmin = '',
    this.directeur = '',
    this.logo,
    this.signature,
    this.cachet,
    required this.classeNom,
    this.niveau = '',
    required this.eleveNom,
    required this.elevePrenom,
    required this.matricule,
    required this.sexe,
    this.dateNaissance,
    this.lieuNaissance = '',
    this.photo,
    required this.lignes,
    this.moyenne,
    this.rang,
    this.exAequo = false,
    required this.effectif,
    this.moyenneClasse,
    this.meilleureMoyenne,
    this.plusFaibleMoyenne,
    this.mention = '',
    this.decision = '',
    this.incomplet = false,
    this.horsEchelle = false,
    this.appreciation = '',
    this.decisionConseil = '',
    this.periodes = const [],
    this.recapitulatifFinal = 'Année',
    this.dateEdition,
    this.ministere = '',
    this.ire = '',
    this.depDce = '',
    this.ville = '',
    this.drapeau,
    this.titreSignataire = 'Le Directeur Général',
    this.couleurTableau = '#C2258F',
    this.ponderee = true,
    this.colonnes = const [],
    this.numeroPeriode,
    this.methode = MethodeCalcul.moyenneDesMois,
  });

  final TypeBulletin type;

  /// « Novembre », « Trimestre 1 », « Année scolaire »...
  final String periodeLibelle;
  final String anneeLibelle;

  // Établissement.
  final String etablissementNom;
  final String adresse;
  final String telephone;
  final String email;
  final String devise;

  /// Informations administratives libres (agrément, BP...), une par ligne.
  final String infosAdmin;
  final String directeur;
  final Uint8List? logo;
  final Uint8List? signature;
  final Uint8List? cachet;

  // Classe et élève.
  final String classeNom;
  final String niveau;
  final String eleveNom;
  final String elevePrenom;
  final String matricule;

  /// 'M' ou 'F'.
  final String sexe;

  /// « AAAA-MM-JJ » ou null.
  final String? dateNaissance;
  final String lieuNaissance;
  final Uint8List? photo;

  // Résultats.
  final List<LigneBulletin> lignes;
  final int? moyenne;
  final int? rang;

  /// Un autre élève de la classe a le même rang.
  final bool exAequo;

  /// Nombre d'élèves classés dans la classe (base du « rang sur N »).
  final int effectif;
  final int? moyenneClasse;
  final int? meilleureMoyenne;
  final int? plusFaibleMoyenne;
  final String mention;

  /// Décision calculée d'après la moyenne (passage, redoublement...).
  final String decision;

  /// Des notes manquent : la moyenne est calculée sur les notes disponibles.
  final bool incomplet;

  /// Formule C du semestre : les moyennes de cette étendue peuvent dépasser 20.
  /// Le bulletin n'écrit alors pas « / 20 », ne porte ni mention ni décision
  /// calculée, et le signale en note.
  final bool horsEchelle;

  // Avis du conseil de classe.
  final String appreciation;
  final String decisionConseil;

  /// Récapitulatif imprimé sous la synthèse : les périodes de l'année
  /// (bulletin annuel) ou les mois qui composent un semestre à compositions
  /// (bulletin de semestre), suivis d'une dernière colonne.
  final List<ResumePeriode> periodes;

  /// Titre de la dernière colonne du récapitulatif : « Année » pour le
  /// bulletin annuel, « Semestre 1 »... pour un bulletin de semestre.
  final String recapitulatifFinal;

  /// Date d'édition imprimée en pied de page ; l'heure du jour si null.
  final DateTime? dateEdition;

  // Établissement : en-tête et pied du « Modèle Guinée ».
  final String ministere;
  final String ire;
  final String depDce;
  final String ville;

  /// Image du drapeau ; le drapeau de la Guinée dessiné est utilisé si null.
  final Uint8List? drapeau;
  final String titreSignataire;

  /// Couleur de l'en-tête du tableau, au format #RRGGBB.
  final String couleurTableau;

  /// Faux : les coefficients sont ignorés dans le calcul (moyenne simple) ;
  /// le tableau les affiche alors tous à 1.
  final bool ponderee;

  /// Colonnes de détail du « Modèle Guinée » : les mois d'un semestre, les
  /// périodes d'une année. Vide pour un bulletin mensuel ou de composition.
  final List<ColonneBulletin> colonnes;

  /// Numéro de la période (composition 1, semestre 2...) pour un bulletin
  /// périodique ; null sinon.
  final int? numeroPeriode;

  /// Méthode de calcul du cycle de la classe (donne le titre du bulletin).
  final MethodeCalcul methode;

  String get nomComplet => '${eleveNom.toUpperCase()} $elevePrenom';

  /// Note imprimée sous la synthèse quand les moyennes de l'étendue peuvent
  /// dépasser 20 (formule C du semestre).
  static const String noteHorsEchelle =
      'La moyenne peut dépasser 20 (selon la formule de calcul du cycle). Elle '
      'n\'est pas tronquée ; aucune mention ni décision n\'est calculée.';

  /// Moyenne générale telle qu'elle s'imprime : « 14,50 / 20 », ou « 27,11 »
  /// sans « / 20 » quand elle peut dépasser 20. Vide s'il n'y a pas de moyenne.
  String get moyenneImprimee {
    final m = moyenne;
    if (m == null) return '';
    return horsEchelle ? formaterCentiemes(m) : '${formaterCentiemes(m)} / 20';
  }

  /// « Né(e) le 05/03/2011 à Conakry », ou chaîne vide.
  String get naissance {
    final d = dateNaissance;
    final date = (d != null && d.length == 10)
        ? '${d.substring(8, 10)}/${d.substring(5, 7)}/${d.substring(0, 4)}'
        : '';
    final verbe = sexe == 'F' ? 'Née' : 'Né';
    if (date.isEmpty && lieuNaissance.isEmpty) return '';
    final lieu = lieuNaissance.isEmpty ? '' : ' à $lieuNaissance';
    return date.isEmpty ? '$verbe$lieu' : '$verbe le $date$lieu';
  }

  /// « Bulletin du semestre 1 », « Bulletin de la composition 1 (décembre) ».
  static String _titrePeriode(String libelle) {
    final l = libelle.toLowerCase();
    if (l.startsWith('composition')) return 'Bulletin de la $l';
    if (l.startsWith('compo')) return 'Bulletin de la composition${l.substring(5)}';
    return 'Bulletin du $l';
  }

  /// Titre imprimé : « BULLETIN DU TRIMESTRE 1 », « BULLETIN DU MOIS DE NOVEMBRE »...
  String get titre {
    final texte = switch (type) {
      TypeBulletin.mensuel => 'Bulletin du mois de ${periodeLibelle.toLowerCase()}',
      TypeBulletin.periodique => _titrePeriode(periodeLibelle),
      TypeBulletin.annuel => 'Bulletin annuel',
    };
    return texte.toUpperCase();
  }

  /// Titre du bulletin « Modèle Guinée » : « BULLETIN DE NOTES MENSUEL »,
  /// « BULLETIN DE COMPOSITION n° 1 », « BULLETIN DU SEMESTRE 2 »,
  /// « BULLETIN ANNUEL ».
  String get titreGuinee {
    switch (type) {
      case TypeBulletin.mensuel:
        return 'BULLETIN DE NOTES MENSUEL';
      case TypeBulletin.annuel:
        return 'BULLETIN ANNUEL';
      case TypeBulletin.periodique:
        final n = numeroPeriode;
        if (methode == MethodeCalcul.compositions && n != null) {
          return 'BULLETIN DE COMPOSITION n° $n';
        }
        if (methode == MethodeCalcul.semestresCompo && n != null) {
          return 'BULLETIN DU SEMESTRE $n';
        }
        return titre;
    }
  }
}

