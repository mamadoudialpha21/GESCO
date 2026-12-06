import 'package:flutter_test/flutter_test.dart';
import 'package:gesco/domain/formule.dart';

/// Langage des formules : lecture, priorités, fonctions, valeurs manquantes,
/// messages d'erreur. Les résultats attendus sont calculés à la main.
Fraction? calcul(String texte, [Map<String, Fraction?> variables = const {}]) =>
    Formule.analyser(texte).evaluer((nom) => variables[nom]);

Matcher erreurContenant(String morceau) => throwsA(
      isA<ErreurFormule>().having((e) => e.message, 'message', contains(morceau)),
    );

void main() {
  group('fractions exactes', () {
    test('toujours réduites, dénominateur positif', () {
      expect(Fraction(2, 4), Fraction(1, 2));
      expect(Fraction(2, 4).toString(), '1/2');
      expect(Fraction(1, -2).numerateur, -1);
      expect(Fraction(1, -2).denominateur, 2);
      expect(Fraction(0, 7), Fraction(0));
      expect(Fraction(6, 3).toString(), '2');
    });

    test('opérations', () {
      expect(Fraction(1, 3) + Fraction(1, 6), Fraction(1, 2));
      expect(Fraction(1, 2) - Fraction(1, 3), Fraction(1, 6));
      expect(Fraction(2, 3) * Fraction(3, 4), Fraction(1, 2));
      expect(Fraction(1, 2) / Fraction(1, 4), Fraction(2));
      expect(-Fraction(3, 5), Fraction(-3, 5));
    });

    test('division par zéro et nombres trop grands sont refusés', () {
      expect(() => Fraction(1, 0), erreurContenant('Division par zéro'));
      expect(() => Fraction(1) / Fraction(0), erreurContenant('Division par zéro'));
      expect(() => Fraction(2000000000), erreurContenant('trop grand'));
    });

    test('arrondi à l\'entier : les demis vont vers le haut', () {
      // 7/2 = 3,5 -> 4 ; 10/3 = 3,33 -> 3 ; 5/2 = 2,5 -> 3 ; 1/2 -> 1
      expect(Fraction(7, 2).arrondiAuEntier(), 4);
      expect(Fraction(10, 3).arrondiAuEntier(), 3);
      expect(Fraction(5, 2).arrondiAuEntier(), 3);
      expect(Fraction(1, 2).arrondiAuEntier(), 1);
      expect(Fraction(0).arrondiAuEntier(), 0);
      // -1/2 -> 0 ; -3/2 = -1,5 -> -1 ; -7/3 = -2,33 -> -2
      expect(Fraction(-1, 2).arrondiAuEntier(), 0);
      expect(Fraction(-3, 2).arrondiAuEntier(), -1);
      expect(Fraction(-7, 3).arrondiAuEntier(), -2);
    });

    test('comparaison', () {
      expect(Fraction(1, 3).compareTo(Fraction(1, 2)), lessThan(0));
      expect(Fraction(2, 3).compareTo(Fraction(4, 6)), 0);
      expect(Fraction(3, 2).compareTo(Fraction(1)), greaterThan(0));
    });
  });

  group('lecture et priorités', () {
    test('multiplication avant addition, parenthèses, de gauche à droite', () {
      expect(calcul('2 + 3 * 4'), Fraction(14));
      expect(calcul('(2 + 3) * 4'), Fraction(20));
      expect(calcul('10 - 4 - 3'), Fraction(3));
      expect(calcul('8 / 4 / 2'), Fraction(1));
      expect(calcul('2 + 6 / 3'), Fraction(4));
    });

    test('signes', () {
      expect(calcul('-3 + 5'), Fraction(2));
      expect(calcul('2 * -3'), Fraction(-6));
      expect(calcul('--4'), Fraction(4));
      expect(calcul('+5'), Fraction(5));
    });

    test('virgule ou point décimal', () {
      expect(calcul('0,5 * 4'), Fraction(2));
      expect(calcul('1.5 + 1,5'), Fraction(3));
      expect(calcul('12,25'), Fraction(49, 4));
    });

    test('signes × et ÷ acceptés', () {
      expect(calcul('6 × 2 ÷ 4'), Fraction(3));
    });

    test('espaces et retours à la ligne sont sans effet', () {
      expect(calcul('  2\n+\t3  '), Fraction(5));
    });

    test('variables : minuscules, sans accent', () {
      expect(
        Formule.analyser('Décembre + JANVIER * 2').variables,
        {'decembre', 'janvier'},
      );
      expect(
        calcul('Décembre + 1', {'decembre': Fraction(4)}),
        Fraction(5),
      );
    });
  });

  group('fonctions', () {
    test('moy, somme, min, max', () {
      expect(calcul('moy(10; 12; 14)'), Fraction(12));
      expect(calcul('moyenne(1; 2)'), Fraction(3, 2));
      expect(calcul('MOY(1;3)'), Fraction(2));
      expect(calcul('somme(1; 2; 3)'), Fraction(6));
      expect(calcul('min(4; 2; 9)'), Fraction(2));
      expect(calcul('max(4; 2; 9)'), Fraction(9));
    });

    test('la virgule sépare les valeurs seulement hors d\'un nombre', () {
      expect(calcul('moy(10, 12)'), Fraction(11));
      // 12,5 est un seul nombre : la moyenne d'une valeur.
      expect(calcul('moy(12,5)'), Fraction(25, 2));
      expect(calcul('moy(12,5; 13,5)'), Fraction(13));
    });

    test('arrondi au centième, demi vers le haut', () {
      expect(calcul('arrondi(10 / 3)'), Fraction(333, 100));
      expect(calcul('arrondi(2 / 3)'), Fraction(67, 100));
      // 0,005 -> 0,01 (le demi monte)
      expect(calcul('arrondi(0,005)'), Fraction(1, 100));
      expect(calcul('arrondi(0,004)'), Fraction(0));
    });

    test('exemple du semestre 1 (formule A) : 17,04', () {
      // Autres mois 14 ; 15,33 ; 16 : moyenne 45,33 / 3 = 15,11 exactement.
      // (2 x 18 + 15,11) / 3 = 51,11 / 3 = 5111/300 = 17,0366...
      expect(
        calcul('(2 * 18 + arrondi(moy(14; 15,33; 16))) / 3'),
        Fraction(5111, 300),
      );
    });
  });

  group('valeurs manquantes', () {
    test('une valeur manquante rend le calcul impossible', () {
      expect(calcul('a + 1'), isNull);
      expect(calcul('a * 0'), isNull);
      expect(calcul('2 * a / 3'), isNull);
      expect(calcul('arrondi(a)'), isNull);
      expect(calcul('-a'), isNull);
    });

    test('moy, somme, min et max ignorent les valeurs manquantes', () {
      final v = {'a': null, 'b': Fraction(6), 'c': Fraction(10)};
      expect(calcul('moy(a; b; c)', v), Fraction(8));
      expect(calcul('somme(a; b)', v), Fraction(6));
      expect(calcul('min(a; b; c)', v), Fraction(6));
      expect(calcul('max(a; b; c)', v), Fraction(10));
    });

    test('toutes les valeurs manquantes : pas de résultat', () {
      expect(calcul('moy(a; b)'), isNull);
      expect(calcul('somme(a)'), isNull);
    });

    test('un zéro saisi n\'est pas une valeur manquante', () {
      expect(calcul('moy(a; b)', {'a': Fraction(0), 'b': Fraction(10)}), Fraction(5));
    });

    test('division par zéro : erreur de calcul, sauf si une valeur manque', () {
      expect(() => calcul('1 / 0'), erreurContenant('Division par zéro'));
      expect(() => calcul('12 / (a - a)', {'a': Fraction(3)}),
          erreurContenant('Division par zéro'));
      expect(calcul('a / 0'), isNull);
    });
  });

  group('messages d\'erreur en français', () {
    test('formule vide', () {
      expect(() => Formule.analyser(''), erreurContenant('vide'));
      expect(() => Formule.analyser('   '), erreurContenant('vide'));
    });

    test('parenthèses', () {
      expect(() => Formule.analyser('(2 + 3'), erreurContenant('parenthèse fermante'));
      expect(() => Formule.analyser('2 + 3)'), erreurContenant('sans parenthèse ouvrante'));
    });

    test('formule incomplète ou valeur manquante', () {
      expect(() => Formule.analyser('2 +'), erreurContenant('incomplète'));
      expect(() => Formule.analyser('*3'), erreurContenant('Une valeur est attendue'));
      expect(() => Formule.analyser('moy(1;;2)'), erreurContenant('Une valeur est attendue'));
    });

    test('opérateur oublié', () {
      expect(() => Formule.analyser('2 3'), erreurContenant('opérateur'));
      expect(() => Formule.analyser('2 janvier'), erreurContenant('opérateur'));
      expect(() => Formule.analyser('2 (3 + 4)'), erreurContenant('opérateur'));
    });

    test('caractère non autorisé, avec sa place', () {
      expect(() => Formule.analyser('2 \$ 3'), erreurContenant('Caractère non autorisé'));
      try {
        Formule.analyser('2 \$ 3');
        fail('une erreur était attendue');
      } on ErreurFormule catch (e) {
        expect(e.position, 2);
        expect(e.toString(), contains('caractère 3'));
      }
    });

    test('fonctions', () {
      expect(() => Formule.analyser('foo(1)'), erreurContenant('Fonction inconnue'));
      expect(() => Formule.analyser('arrondi(1; 2)'), erreurContenant('une seule valeur'));
      expect(() => Formule.analyser('moy()'), erreurContenant('au moins une valeur'));
    });

    test('séparateur hors d\'une fonction', () {
      expect(() => Formule.analyser('1; 2'), erreurContenant('séparateur'));
    });

    test('nombre trop long', () {
      expect(() => Formule.analyser('1234567890'), erreurContenant('trop long'));
    });

    test('essayer retourne null au lieu de lever', () {
      expect(Formule.essayer('2 +'), isNull);
      expect(Formule.essayer('2 + 2'), isNotNull);
    });
  });

  group('bornes (plus petite et plus grande valeur possibles)', () {
    final zeroVingt = Intervalle(Fraction(0), Fraction(20));
    String? meme(String nom) => nom;

    test('une moyenne pondérée reste entre 0 et 20', () {
      final b = Formule.analyser('(2 * a + b) / 3').bornes(
        cleDe: meme,
        intervalles: {'a': zeroVingt, 'b': zeroVingt},
      )!;
      expect(b.min, Fraction(0));
      expect(b.max, Fraction(20));
    });

    test('la formule C dépasse 20 : (2 x 20 + 20 + 20 + 20) / 3 = 100/3', () {
      final b = Formule.analyser('(2 * a + b + c + d) / 3').bornes(
        cleDe: meme,
        intervalles: {'a': zeroVingt, 'b': zeroVingt, 'c': zeroVingt, 'd': zeroVingt},
      )!;
      expect(b.max, Fraction(100, 3));
      expect(b.min, Fraction(0));
    });

    test('une soustraction peut être négative', () {
      final b = Formule.analyser('a - b').bornes(
        cleDe: meme,
        intervalles: {'a': zeroVingt, 'b': zeroVingt},
      )!;
      expect(b.min, Fraction(-20));
      expect(b.max, Fraction(20));
    });

    test('deux noms pour la même valeur ne sont pas comptés deux fois', () {
      // « compo » et « janvier » désignent le même mois : a - b vaut toujours 0.
      final b = Formule.analyser('compo - janvier').bornes(
        cleDe: (nom) => 'm1',
        intervalles: {'m1': zeroVingt},
      )!;
      expect(b.min, Fraction(0));
      expect(b.max, Fraction(0));
    });

    test('une formule qui divise toujours par zéro n\'a pas de bornes', () {
      expect(
        Formule.analyser('1 / (a - a)').bornes(cleDe: meme, intervalles: {'a': zeroVingt}),
        isNull,
      );
    });
  });
}
