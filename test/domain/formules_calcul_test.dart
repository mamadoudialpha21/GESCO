import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gesco/domain/calendrier.dart';
import 'package:gesco/domain/formule.dart';
import 'package:gesco/domain/formules_calcul.dart';

/// Formules par cycle : variables, validation, modèles, bornes, enregistrement.
/// Valeurs attendues calculées à la main (centièmes : 1627 = 16,27).
void main() {
  final semestres = Calendrier.semestresCompo.periodesFormules;
  final s1 = semestres[0];
  final s2 = semestres[1];
  final compositions = Calendrier.compositions.periodesFormules;

  FormulesCalcul formules(String t1, String t2, String annee) =>
      FormulesCalcul(periodes: {'t1': t1, 't2': t2}, annee: annee);

  group('noms de variables', () {
    test('les mois, avec leurs accents', () {
      expect(nomVariableMois(10), 'octobre');
      expect(nomVariableMois(12), 'décembre');
      expect(nomVariableMois(2), 'février');
      expect(nomVariableMois(6), 'juin');
    });

    test('numéro de période : lettre p, s, t ou c', () {
      expect(FormulesCalcul.numeroPeriode('p1'), 1);
      expect(FormulesCalcul.numeroPeriode('s2'), 2);
      expect(FormulesCalcul.numeroPeriode('t3'), 3);
      expect(FormulesCalcul.numeroPeriode('c1'), 1);
      expect(FormulesCalcul.numeroPeriode('p10'), 10);
      expect(FormulesCalcul.numeroPeriode('x1'), isNull);
      expect(FormulesCalcul.numeroPeriode('p'), isNull);
      expect(FormulesCalcul.numeroPeriode('janvier'), isNull);
    });
  });

  group('calcul d\'une période', () {
    // Moyennes mensuelles de l'exemple de contrôle : octobre 14,00 ; novembre
    // 15,33 ; décembre 16,00 ; janvier (composition 1) 18,00.
    int? mois(int m) => const {10: 1400, 11: 1533, 12: 1600, 1: 1800}[m];

    test('formule B : (2 x 18 + 45,33) / 5 = 16,266 -> 16,27', () {
      expect(
        FormulesCalcul.calculerPeriode(
          '(2 * janvier + octobre + novembre + décembre) / 5',
          s1,
          mois,
        ),
        1627,
      );
    });

    test('formule C : 81,33 / 3 = 27,11, sans troncature', () {
      expect(
        FormulesCalcul.calculerPeriode(
          '(2 * janvier + octobre + novembre + décembre) / 3',
          s1,
          mois,
        ),
        2711,
      );
    });

    test('majuscules, accents et abréviations sont acceptés', () {
      expect(FormulesCalcul.calculerPeriode('DECEMBRE', s1, mois), 1600);
      expect(FormulesCalcul.calculerPeriode('Décembre', s1, mois), 1600);
      expect(FormulesCalcul.calculerPeriode('oct + nov', s1, mois), 2933);
    });

    test('« compo » est le mois de composition de la période', () {
      expect(FormulesCalcul.calculerPeriode('compo', s1, mois), 1800);
      // Au semestre 2, compo = juin : pas de note de juin ici.
      expect(FormulesCalcul.calculerPeriode('compo', s2, mois), isNull);
    });

    test('un mois qui n\'est pas dans la période n\'a pas de valeur', () {
      expect(FormulesCalcul.calculerPeriode('juin + 1', s1, mois), isNull);
    });

    test('un résultat négatif n\'est pas une moyenne', () {
      expect(FormulesCalcul.calculerPeriode('octobre - janvier', s1, mois), isNull);
    });

    test('formule illisible : pas de moyenne, jamais d\'exception', () {
      expect(FormulesCalcul.calculerPeriode('(octobre', s1, mois), isNull);
      expect(FormulesCalcul.calculerPeriode('', s1, mois), isNull);
    });

    test('la moyenne d\'un mois n\'est demandée qu\'une fois', () {
      var appels = 0;
      FormulesCalcul.calculerPeriode('octobre + octobre + octobre', s1, (m) {
        appels++;
        return 1000;
      });
      expect(appels, 1);
    });
  });

  group('calcul de l\'année', () {
    test('(S1 + S2) / 2 : (15,56 + 14,00) / 2 = 14,78', () {
      expect(FormulesCalcul.calculerAnnee('(S1 + S2) / 2', [1556, 1400]), 1478);
    });

    test('pondérée : (S1 + 2 x S2) / 3 = 43,56 / 3 = 14,52', () {
      expect(FormulesCalcul.calculerAnnee('(S1 + 2 * S2) / 3', [1556, 1400]), 1452);
    });

    test('toutes les lettres désignent la période de même numéro', () {
      expect(FormulesCalcul.calculerAnnee('p1 + s1 + t1 + c1', [100, 200]), 400);
      expect(FormulesCalcul.calculerAnnee('p2', [100, 200]), 200);
    });

    test('une période sans moyenne : pas de moyenne annuelle, sauf avec moy()', () {
      expect(FormulesCalcul.calculerAnnee('(S1 + S2) / 2', [1556, null]), isNull);
      expect(FormulesCalcul.calculerAnnee('moy(S1; S2)', [1556, null]), 1556);
    });

    test('une période qui n\'existe pas n\'a pas de valeur', () {
      expect(FormulesCalcul.calculerAnnee('S1 + S3', [1000, 1000]), isNull);
    });
  });

  group('mois et périodes utilisés (pour savoir si les notes sont complètes)', () {
    test('seuls les mois écrits dans la formule comptent', () {
      final f = formules('(octobre + janvier) / 2', 'compo', 'S1');
      expect(f.moisUtilises(s1), {10, 1});
      expect(f.moisUtilises(s2), {6});
    });

    test('formule illisible : tous les mois de la période', () {
      final f = formules('(octobre', 'compo', 'S1');
      expect(f.moisUtilises(s1), {10, 11, 12, 1});
    });

    test('périodes utilisées par la formule de l\'année', () {
      expect(formules('janvier', 'juin', 'S2 * 2').periodesUtilisees(2), {1});
      expect(formules('janvier', 'juin', '(S1 + S2) / 2').periodesUtilisees(2), {0, 1});
      expect(formules('janvier', 'juin', 'S1 +').periodesUtilisees(2), {0, 1});
    });
  });

  group('modèles de départ', () {
    test('semestres avec composition : A, B, C et moyenne des mois', () {
      expect(
        FormulesCalcul.modelesPour(semestres).map((m) => m.cle),
        ['moyenne_mois', 'formule_a', 'formule_b', 'formule_c'],
      );
    });

    test('compositions : seulement la moyenne des mois', () {
      expect(
        FormulesCalcul.modelesPour(compositions).map((m) => m.cle),
        ['moyenne_mois'],
      );
      expect(FormulesCalcul.depuisModele('formule_a', compositions), isNull);
      expect(FormulesCalcul.depuisModele('inconnu', semestres), isNull);
    });

    test('formule A : texte exact', () {
      final f = FormulesCalcul.depuisModele('formule_a', semestres, prefixe: 'S')!;
      expect(f.periodes['t1'],
          '(2 * janvier + arrondi(moy(octobre; novembre; décembre))) / 3');
      expect(f.periodes['t2'],
          '(2 * juin + arrondi(moy(février; mars; avril; mai))) / 3');
      expect(f.annee, '(S1 + S2) / 2');
      expect(f.modele, 'Semestre avec composition : formule A');
    });

    test('formule B : diviseur = poids + nombre des autres mois (5 puis 6)', () {
      final f = FormulesCalcul.depuisModele('formule_b', semestres, prefixe: 'S')!;
      expect(f.periodes['t1'], '(2 * janvier + octobre + novembre + décembre) / 5');
      expect(f.periodes['t2'], '(2 * juin + février + mars + avril + mai) / 6');
    });

    test('formule C : toujours ÷ 3', () {
      final f = FormulesCalcul.depuisModele('formule_c', semestres, prefixe: 'S')!;
      expect(f.periodes['t1'], '(2 * janvier + octobre + novembre + décembre) / 3');
      expect(f.periodes['t2'], '(2 * juin + février + mars + avril + mai) / 3');
    });

    test('moyenne des mois : semestres et compositions', () {
      final a = FormulesCalcul.depuisModele('moyenne_mois', semestres, prefixe: 'S')!;
      expect(a.periodes['t1'], 'moy(octobre; novembre; décembre; janvier)');
      expect(a.periodes['t2'], 'moy(février; mars; avril; mai; juin)');
      expect(a.annee, 'moy(S1; S2)');
      final c = FormulesCalcul.depuisModele('moyenne_mois', compositions, prefixe: 'C')!;
      expect(c.periodes, {'t1': 'décembre', 't2': 'mars', 't3': 'juin'});
      expect(c.annee, 'moy(C1; C2; C3)');
    });

    test('tous les modèles sont des formules valides', () {
      for (final m in FormulesCalcul.modelesPour(semestres)) {
        final f = FormulesCalcul.depuisModele(m.cle, semestres, prefixe: 'S')!;
        expect(f.erreurs(semestres), isEmpty, reason: m.cle);
      }
      final c = FormulesCalcul.depuisModele('moyenne_mois', compositions, prefixe: 'C')!;
      expect(c.erreurs(compositions), isEmpty);
    });

    test('la lettre des périodes dépend du calendrier', () {
      expect(Calendrier.semestresCompo.prefixePeriode, 'S');
      expect(Calendrier.trimestres.prefixePeriode, 'T');
      expect(Calendrier.compositions.prefixePeriode, 'C');
    });
  });

  group('validation avant activation', () {
    test('des formules correctes ne donnent aucune erreur', () {
      expect(
        formules('(2 * janvier + octobre + novembre + décembre) / 5',
                '(2 * juin + février + mars + avril + mai) / 6', '(S1 + S2) / 2')
            .erreurs(semestres),
        isEmpty,
      );
    });

    test('formule vide', () {
      final e = formules('', 'compo', 'S1').erreurs(semestres);
      expect(e, hasLength(1));
      expect(e.first, contains('Semestre 1'));
      expect(e.first, contains('vide'));
      expect(formules('compo', 'compo', ' ').erreurs(semestres).single,
          contains('Formule de l\'année'));
    });

    test('erreur de syntaxe, avec le nom de la période', () {
      final e = formules('(2 * janvier', 'compo', 'S1').erreurs(semestres);
      expect(e.single, contains('Semestre 1'));
      expect(e.single, contains('parenthèse fermante'));
    });

    test('un mois d\'une autre période est refusé', () {
      final e = formules('mai + janvier', 'compo', 'S1').erreurs(semestres);
      expect(e.single, contains('« mai » n\'appartient pas à cette période'));
      expect(e.single, contains('octobre, novembre, décembre, janvier'));
    });

    test('un mot inconnu n\'est pas un mois', () {
      final e = formules('octobre + toto', 'compo', 'S1').erreurs(semestres);
      expect(e.single, contains('« toto » n\'est pas un mois'));
    });

    test('« compo » sans mois de composition', () {
      final f = FormulesCalcul(
        periodes: {'t1': 'compo', 't2': 'mars', 't3': 'juin'},
        annee: 'C1',
      );
      final e = f.erreurs(compositions);
      expect(e.single, contains('« compo » n\'existe pas'));
    });

    test('une formule sans aucune note est refusée', () {
      final e = formules('12', 'compo', 'S1').erreurs(semestres);
      expect(e.single, contains('n\'utilise aucune note'));
    });

    test('une formule qui peut être négative est refusée', () {
      final e = formules('octobre - janvier', 'compo', 'S1').erreurs(semestres);
      // Deux messages : le semestre 1 et, par ricochet, la formule de l'année
      // (qui reprend S1, donc peut être négative elle aussi).
      expect(e, hasLength(2));
      expect(e.first, startsWith('Formule de « Semestre 1 » : '));
      expect(e.first, contains('moyenne négative'));
      expect(e.first, contains('-20,00'));
      expect(e.last, startsWith('Formule de l\'année : '));
      expect(e.last, contains('moyenne négative'));
    });

    test('une formule qui divise toujours par zéro est refusée', () {
      final e = formules('octobre / (janvier - janvier)', 'compo', 'S1').erreurs(semestres);
      expect(e.single, contains('impossible'));
    });

    test('une formule enregistrée pour une période qui n\'existe pas', () {
      final f = FormulesCalcul(
        periodes: {'t1': 'janvier', 't2': 'juin', 't9': 'janvier'},
        annee: 'S1',
      );
      expect(f.erreurs(semestres).single, contains('« t9 »'));
    });

    test('formule de l\'année : période inconnue, sans période, négative', () {
      expect(formules('janvier', 'juin', 'S1 + S3').erreurs(semestres).single,
          contains('« s3 » n\'est pas une période de ce cycle'));
      expect(formules('janvier', 'juin', '12').erreurs(semestres).single,
          contains('n\'utilise aucune période'));
      expect(formules('janvier', 'juin', 'S1 - S2').erreurs(semestres).single,
          contains('moyenne négative'));
      expect(formules('janvier', 'juin', '(S1 + ').erreurs(semestres).single,
          contains('incomplète'));
    });

    test('plusieurs problèmes sont tous signalés', () {
      final e = formules('mai', '', 'S9').erreurs(semestres);
      expect(e, hasLength(3));
    });
  });

  group('dépassement de 20', () {
    FormulesCalcul modele(String cle) =>
        FormulesCalcul.depuisModele(cle, semestres, prefixe: 'S')!;

    test('formules A et B : les moyennes restent sur 20', () {
      for (final cle in ['formule_a', 'formule_b', 'moyenne_mois']) {
        final f = modele(cle);
        expect(f.periodePeutDepasserVingt(s1), isFalse, reason: cle);
        expect(f.periodePeutDepasserVingt(s2), isFalse, reason: cle);
        expect(f.anneePeutDepasserVingt(semestres), isFalse, reason: cle);
      }
    });

    test('formule C : jusqu\'à 33,33 au semestre 1 et 40 au semestre 2', () {
      final f = modele('formule_c');
      expect(f.periodePeutDepasserVingt(s1), isTrue);
      expect(f.periodePeutDepasserVingt(s2), isTrue);
      expect(f.anneePeutDepasserVingt(semestres), isTrue);
      // S1 : (2 x 20 + 3 x 20) / 3 = 100/3 ; S2 : (2 x 20 + 4 x 20) / 3 = 40.
      expect(f.bornesPeriode(s1)!.max, Fraction(100, 3));
      expect(f.bornesPeriode(s2)!.max, Fraction(40));
      expect(f.bornesPeriode(s1)!.min, Fraction(0));
      // Année : (100/3 + 40) / 2 = 110/3.
      expect(f.bornesAnnee(semestres)!.max, Fraction(110, 3));
    });

    test('formule A : bornes exactes 0 et 20', () {
      final b = modele('formule_a').bornesPeriode(s1)!;
      expect(b.min, Fraction(0));
      expect(b.max, Fraction(20));
    });

    test('une formule sans erreur peut dépasser 20 : c\'est un avertissement', () {
      final f = formules('octobre + novembre', 'juin', 'S1');
      expect(f.erreurs(semestres), isEmpty);
      expect(f.periodePeutDepasserVingt(s1), isTrue);
    });
  });

  group('enregistrement avec le calendrier', () {
    final f = FormulesCalcul.depuisModele('formule_a', semestres, prefixe: 'S')!;

    test('aller-retour JSON à l\'identique', () {
      final cal = Calendrier.semestresCompo.copyWith(formules: f);
      final relu = Calendrier.fromJsonString(cal.toJsonString());
      expect(relu, cal);
      expect(relu.formules, f);
      expect(relu.formules!.periodes['t1'], f.periodes['t1']);
      expect(relu.formules!.annee, '(S1 + S2) / 2');
      expect(relu.formules!.modele, 'Semestre avec composition : formule A');
      expect(relu.erreurs(), isEmpty);
    });

    test('un calendrier sans formules n\'écrit pas la clé : anciennes bases intactes', () {
      final json = jsonDecode(Calendrier.semestresCompo.toJsonString()) as Map<String, dynamic>;
      expect(json.containsKey('formules'), isFalse);
      final relu = Calendrier.fromJsonString(jsonEncode(json));
      expect(relu.formules, isNull);
      expect(relu, Calendrier.semestresCompo);
    });

    test('les formules distinguent deux calendriers', () {
      final avec = Calendrier.semestresCompo.copyWith(formules: f);
      expect(avec == Calendrier.semestresCompo, isFalse);
      expect(avec.hashCode == Calendrier.semestresCompo.hashCode, isFalse);
      expect(avec.copyWith(formules: f), avec);
    });

    test('retirer les formules revient au modèle GESCO', () {
      final avec = Calendrier.semestresCompo.copyWith(formules: f);
      expect(avec.copyWith(sansFormules: true), Calendrier.semestresCompo);
      expect(avec.copyWith(moyenneMensuelle: false).formules, f);
    });

    test('un calendrier dont les formules sont invalides est invalide', () {
      final mauvais = Calendrier.semestresCompo.copyWith(
        formules: formules('mai', 'juin', 'S1'),
      );
      expect(mauvais.erreurs(), isNotEmpty);
      expect(mauvais.erreurs().first, contains('Semestre 1'));
    });

    test('formules illisibles dans le JSON : refusées', () {
      final json = jsonDecode(Calendrier.semestresCompo.toJsonString()) as Map<String, dynamic>;
      json['formules'] = {'annee': 'S1'};
      expect(() => Calendrier.fromJsonString(jsonEncode(json)), throwsA(anything));
      json['formules'] = {
        'periodes': {'t1': 5},
        'annee': 'S1',
      };
      expect(() => Calendrier.fromJsonString(jsonEncode(json)), throwsA(anything));
    });

    test('égalité des formules : texte, modèle et année', () {
      expect(f == FormulesCalcul.depuisModele('formule_a', semestres, prefixe: 'S'), isTrue);
      expect(f == f.copyWith(annee: 'S1'), isFalse);
      expect(f == f.copyWith(modele: ''), isFalse);
      expect(f == f.copyWith(periodes: {...f.periodes, 't1': 'janvier'}), isFalse);
    });
  });
}
