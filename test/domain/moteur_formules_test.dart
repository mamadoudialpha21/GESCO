import 'package:flutter_test/flutter_test.dart';
import 'package:gesco/domain/calendrier.dart';
import 'package:gesco/domain/formules_calcul.dart';
import 'package:gesco/domain/modeles.dart';
import 'package:gesco/domain/moteur_resultats.dart';

/// Le moteur applique les formules de l'administrateur à la place du modèle
/// GESCO. Valeurs attendues calculées à la main (centièmes : 1556 = 15,56).
///
/// Données : les mêmes que `formule_semestre_test.dart`, pour comparer une
/// formule écrite à la main avec les formules A, B et C intégrées.
const maths = MatiereCoef(id: 1, nom: 'Maths', coefficient: 100);
const francais = MatiereCoef(id: 2, nom: 'Français', coefficient: 100);

Map<int, Saisie> notes(Map<int, int> parMois) => {
      for (final e in parMois.entries) e.key: Saisie.valeur(e.value),
    };

DonneesEleve eleve(int id, Map<int, Map<int, Saisie>> saisies) => DonneesEleve(
      inscriptionId: id,
      nom: 'NOM$id',
      prenom: 'P$id',
      sexe: 'F',
      saisies: saisies,
    );

MoteurResultats moteur(
  List<DonneesEleve> eleves,
  Calendrier calendrier, {
  List<MatiereCoef> matieres = const [maths, francais],
  FormuleSemestre formule = FormuleSemestre.a,
}) =>
    MoteurResultats(
      matieres: matieres,
      eleves: eleves,
      calendrier: calendrier,
      config: ConfigResultats.defaut.avecRegles(formuleSemestre: formule),
    );

Calendrier avecModele(Calendrier base, String cle) => base.copyWith(
      formules: FormulesCalcul.depuisModele(
        cle,
        base.periodesFormules,
        prefixe: base.prefixePeriode,
      ),
    );

void main() {
  final cal = Calendrier.semestresCompo;
  final s1 = Portee.periode(cal.periodes[0]);
  final s2 = Portee.periode(cal.periodes[1]);
  const annee = Portee.annee();

  // Deux matières de coefficient 1 : la moyenne d'un mois = (maths + français) / 2.
  //   Octobre 13,00 ; novembre 11,00 ; décembre 14,00 ; janvier 17,00 (compo 1)
  //   Février 12,00 ; mars 12,00 ; avril 10,00 ; mai 14,00 ; juin 15,00 (compo 2)
  //   S1 : A 15,56   B 14,40   C 24,00
  //   S2 : A 14,00   B 13,00   C 26,00
  //   Année : A 14,78   B 13,70   C 25,00
  final e = eleve(1, {
    1: notes({10: 1200, 11: 1000, 12: 1500, 1: 1600, 2: 1100, 3: 1400, 4: 900, 5: 1300, 6: 1400}),
    2: notes({10: 1400, 11: 1200, 12: 1300, 1: 1800, 2: 1300, 3: 1000, 4: 1100, 5: 1500, 6: 1600}),
  });

  group('une formule écrite donne les mêmes résultats que les formules intégrées', () {
    const attendus = {
      'formule_a': [1556, 1400, 1478],
      'formule_b': [1440, 1300, 1370],
      'formule_c': [2400, 2600, 2500],
    };
    const formules = {
      'formule_a': FormuleSemestre.a,
      'formule_b': FormuleSemestre.b,
      'formule_c': FormuleSemestre.c,
    };

    for (final cle in attendus.keys) {
      test('modèle $cle : semestres et année, valeurs calculées à la main', () {
        final m = moteur([e], avecModele(cal, cle));
        expect(m.moyenne(e, s1), attendus[cle]![0]);
        expect(m.moyenne(e, s2), attendus[cle]![1]);
        expect(m.moyenne(e, annee), attendus[cle]![2]);
      });

      test('modèle $cle : identique à la formule intégrée, notes par matière comprises', () {
        final ecrite = moteur([e], avecModele(cal, cle));
        final integree = moteur([e], cal, formule: formules[cle]!);
        for (final portee in [s1, s2, annee]) {
          expect(ecrite.moyenne(e, portee), integree.moyenne(e, portee), reason: '$cle');
          for (final matiere in [1, 2]) {
            expect(
              ecrite.noteMatiere(e, matiere, portee),
              integree.noteMatiere(e, matiere, portee),
              reason: '$cle matière $matiere',
            );
          }
        }
      });
    }

    test('la formule choisie dans « Mentions et décisions » est sans effet quand des formules sont écrites',
        () {
      final ecrite = avecModele(cal, 'formule_a');
      for (final f in FormuleSemestre.values) {
        expect(moteur([e], ecrite, formule: f).moyenne(e, s1), 1556, reason: f.code);
      }
    });

    test('exemple de contrôle (une matière) : A 17,04 ; B 16,27 ; C 27,11', () {
      final un = eleve(2, {
        1: notes({10: 1400, 11: 1533, 12: 1600, 1: 1800}),
      });
      for (final c in {'formule_a': 1704, 'formule_b': 1627, 'formule_c': 2711}.entries) {
        expect(
          moteur([un], avecModele(cal, c.key), matieres: const [maths]).moyenne(un, s1),
          c.value,
          reason: c.key,
        );
      }
    });
  });

  group('formules libres', () {
    test('année pondérée : (S1 + 2 x S2) / 3 = (15,56 + 28,00) / 3 = 14,52', () {
      final f = FormulesCalcul.depuisModele('formule_a', cal.periodesFormules, prefixe: 'S')!
          .copyWith(annee: '(S1 + 2 * S2) / 3');
      final m = moteur([e], cal.copyWith(formules: f));
      expect(m.moyenne(e, s1), 1556);
      expect(m.moyenne(e, s2), 1400);
      expect(m.moyenne(e, annee), 1452);
    });

    test('semestre : moyenne de quatre mois précis = (13 + 11 + 14 + 17) / 4 = 13,75', () {
      final f = FormulesCalcul(
        periodes: {
          't1': 'moy(octobre; novembre; décembre; janvier)',
          't2': 'max(février; mars; avril; mai; juin)',
        },
        annee: 'moy(S1; S2)',
      );
      final m = moteur([e], cal.copyWith(formules: f));
      expect(m.moyenne(e, s1), 1375);
      // S2 : la meilleure des moyennes mensuelles = juin 15,00.
      expect(m.moyenne(e, s2), 1500);
      // Année : (13,75 + 15,00) / 2 = 14,375 -> 14,38 (le demi monte).
      expect(m.moyenne(e, annee), 1438);
    });

    test('formule sur un seul mois : seul ce mois compte', () {
      final f = FormulesCalcul(
        periodes: {'t1': 'octobre', 't2': 'juin'},
        annee: 'S1',
      );
      final m = moteur([e], cal.copyWith(formules: f));
      expect(m.moyenne(e, s1), 1300);
      expect(m.moyenne(e, s2), 1500);
      expect(m.moyenne(e, annee), 1300);
    });

    test('note d\'une matière : la formule s\'applique matière par matière', () {
      // Maths : octobre 12, novembre 10, décembre 15, janvier 16.
      // (2 x 16 + arrondi((12 + 10 + 15) / 3 = 12,33)) / 3 = 44,33 / 3 = 14,7766 -> 14,78
      final m = moteur([e], avecModele(cal, 'formule_a'));
      expect(m.noteMatiere(e, 1, s1), 1478);
      // Français : 14, 12, 13, 18 -> moyenne 13,00 ; (36 + 13) / 3 = 16,33.
      expect(m.noteMatiere(e, 2, s1), 1633);
    });

    test('compositions du primaire : trois compositions, année pondérée', () {
      // Décembre : (14 + 12) / 2 = 13,00 ; mars : (10 + 14) / 2 = 12,00 ;
      // juin : (18 + 16) / 2 = 17,00.
      final prim = eleve(3, {
        1: notes({12: 1400, 3: 1000, 6: 1800}),
        2: notes({12: 1200, 3: 1400, 6: 1600}),
      });
      final c = Calendrier.compositions;
      // Modèle GESCO : (13 + 12 + 17) / 3 = 14,00.
      expect(moteur([prim], c).moyenne(prim, annee), 1400);
      // Moyenne des compositions écrite en formule : même résultat.
      expect(moteur([prim], avecModele(c, 'moyenne_mois')).moyenne(prim, annee), 1400);
      // Dernière composition comptée double : (13 + 12 + 2 x 17) / 4 = 59 / 4 = 14,75.
      final f = FormulesCalcul.depuisModele('moyenne_mois', c.periodesFormules, prefixe: 'C')!
          .copyWith(annee: '(C1 + C2 + 2 * C3) / 4');
      expect(moteur([prim], c.copyWith(formules: f)).moyenne(prim, annee), 1475);
    });

    test('trimestres et séquences : le modèle « moyenne des mois » redonne les résultats historiques', () {
      final regulier = eleve(4, {
        1: {10: Saisie.valeur(1000), 11: Saisie.valeur(1000), 12: Saisie.valeur(1000), 1: Saisie.valeur(1000), 2: Saisie.valeur(1400), 3: Saisie.valeur(1400)},
        2: {10: Saisie.valeur(1600), 11: Saisie.valeur(1600), 12: Saisie.valeur(1600), 1: Saisie.valeur(1600), 2: Saisie.valeur(1400), 3: Saisie.valeur(1400)},
      });
      final base = Calendrier.trimestres.copyWith(sequences: Calendrier.sequencesProposees);
      final avec = avecModele(base, 'moyenne_mois');
      final m = moteur([regulier], avec, matieres: const [maths, francais]);
      // Les poids 400 / 200 de l'ancien test sont ici 100 / 100 : octobre = (10 + 16) / 2 = 13,00.
      expect(m.moyenneMois(regulier, 10), 1300);
      // Trimestre 1 : octobre, novembre, décembre = 13,00 ; trimestre 2 : janvier 13,00,
      // février et mars (14 + 14) / 2 = 14,00 -> (13 + 14 + 14) / 3 = 13,67.
      expect(m.moyenneTrimestre(regulier, 1), 1300);
      expect(m.moyenneTrimestre(regulier, 2), 1367);
      expect(m.moyenneTrimestre(regulier, 3), isNull);
      final sans = moteur([regulier], base);
      expect(m.moyenneAnnuelle(regulier), sans.moyenneAnnuelle(regulier));
      // Séquence « janvier-février » : toujours la moyenne simple de ses mois.
      final q3 = Portee.periode(avec.sequence('q3')!);
      expect(m.moyenne(regulier, q3), sans.moyenne(regulier, q3));
    });
  });

  group('notes manquantes', () {
    // Seuls octobre (13,00) et novembre (11,00) sont saisis ; pas de composition.
    final partiel = eleve(5, {
      1: notes({10: 1200, 11: 1000}),
      2: notes({10: 1400, 11: 1200}),
    });

    test('modèle intégré : la moyenne se calcule sur les mois disponibles', () {
      final m = moteur([partiel], cal);
      // Pas de composition : moyenne des autres mois = (13 + 11) / 2 = 12,00.
      expect(m.moyenne(partiel, s1), 1200);
      expect(m.incomplet(partiel, s1), isTrue);
    });

    test('formule stricte : une note utilisée qui manque donne « pas de moyenne », jamais zéro', () {
      final m = moteur([partiel], avecModele(cal, 'formule_a'));
      expect(m.moyenne(partiel, s1), isNull);
      expect(m.moyenne(partiel, annee), isNull);
      expect(m.incomplet(partiel, s1), isTrue);
    });

    test('moy() ignore les mois manquants : (13 + 11) / 2 = 12,00', () {
      final m = moteur([partiel], avecModele(cal, 'moyenne_mois'));
      expect(m.moyenne(partiel, s1), 1200);
      // Semestre 2 sans aucune note : pas de moyenne ; l'année = semestre 1 seul.
      expect(m.moyenne(partiel, s2), isNull);
      expect(m.moyenne(partiel, annee), 1200);
    });

    test('seuls les mois de la formule comptent pour « notes incomplètes »', () {
      final f = FormulesCalcul(
        periodes: {'t1': '(octobre + novembre) / 2', 't2': 'juin'},
        annee: 'S1',
      );
      final m = moteur([partiel], cal.copyWith(formules: f));
      expect(m.moyenne(partiel, s1), 1200);
      expect(m.incomplet(partiel, s1), isFalse);
      // L'année n'utilise que S1 : le semestre 2 vide n'est pas un manque.
      expect(m.moyenne(partiel, annee), 1200);
      expect(m.incomplet(partiel, annee), isFalse);
      // Avec le modèle GESCO, le même élève est incomplet.
      expect(moteur([partiel], cal).incomplet(partiel, s1), isTrue);
    });

    test('absent et dispensé ne comptent pas comme zéro avec une formule', () {
      final absent = eleve(6, {
        1: {10: Saisie.valeur(1200), 11: Saisie.absent()},
        2: {10: Saisie.valeur(1400), 11: Saisie.dispense()},
      });
      final m = moteur([absent], avecModele(cal, 'moyenne_mois'));
      // Novembre : aucune note comptée -> pas de moyenne ; octobre seul = 13,00.
      expect(m.moyenneMois(absent, 11), isNull);
      expect(m.moyenne(absent, s1), 1300);
    });
  });

  group('dépassement de 20 et avertissement', () {
    test('formules C écrites : le semestre peut dépasser 20, aucun seuil ne s\'applique', () {
      final c = avecModele(cal, 'formule_c');
      final config = ConfigResultats.defaut;
      expect(moyennesPeuventDepasserVingt(config, c, s1), isTrue);
      expect(moyennesPeuventDepasserVingt(config, c, s2), isTrue);
      expect(moyennesPeuventDepasserVingt(config, c, annee), isTrue);
      expect(moyennesPeuventDepasserVingt(config, c, Portee.mois(10)), isFalse);
      expect(avertissementEchelle(c), FormulesCalcul.avertissementEchelle);
    });

    test('formules A écrites : rien ne dépasse 20, même si la formule intégrée est C', () {
      final a = avecModele(cal, 'formule_a');
      final config = ConfigResultats.defaut.avecRegles(formuleSemestre: FormuleSemestre.c);
      expect(moyennesPeuventDepasserVingt(config, a, s1), isFalse);
      expect(moyennesPeuventDepasserVingt(config, a, annee), isFalse);
      // Sans formules écrites, la formule C intégrée dépasse bien 20.
      expect(moyennesPeuventDepasserVingt(config, cal, s1), isTrue);
      expect(avertissementEchelle(cal), FormuleSemestre.avertissementEchelle);
    });

    test('le moteur ne tronque pas : 24,00 au semestre 1', () {
      final m = moteur([e], avecModele(cal, 'formule_c'));
      expect(m.moyenne(e, s1), 2400);
      expect(m.echelleDepassable(s1), isTrue);
    });
  });

  group('résultats et classement', () {
    test('le rang suit les moyennes calculées par la formule', () {
      // Deuxième élève : 10 partout ; les moyennes mensuelles valent 10,00.
      final faible = eleve(7, {
        1: notes({10: 1000, 11: 1000, 12: 1000, 1: 1000}),
        2: notes({10: 1000, 11: 1000, 12: 1000, 1: 1000}),
      });
      final m = moteur([e, faible], avecModele(cal, 'formule_b'));
      final r = m.resultats(s1);
      expect(r[0].moyenne, 1440);
      expect(r[0].rang, 1);
      // B : (2 x 10 + 30) / 5 = 10,00
      expect(r[1].moyenne, 1000);
      expect(r[1].rang, 2);
    });
  });
}
