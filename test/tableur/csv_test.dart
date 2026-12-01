import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gesco/data/erreurs.dart';
import 'package:gesco/tableur/classeur.dart';
import 'package:gesco/tableur/csv.dart';
import 'package:gesco/tableur/xlsx.dart';

Matcher erreurContenant(String texte) => throwsA(
      isA<ErreurGesco>().having((e) => e.message, 'message', contains(texte)),
    );

Uint8List octets(String texte, {bool bom = false}) =>
    Uint8List.fromList([if (bom) ...bomUtf8, ...utf8.encode(texte)]);

List<List<String>> textes(FeuilleLue f) => [
      for (final l in f.lignes) [for (final c in l) c.texte],
    ];

/// Fichiers CSV : écriture (UTF-8 avec BOM, « ; », virgule décimale) et lecture
/// (séparateur et encodage reconnus).
void main() {
  group('écriture', () {
    test('texte exact : en-têtes, guillemets, virgule décimale, cases vides, CRLF', () {
      final texte = ecrireCsv(
        ['a', 'b;c', 'd'],
        [
          ['x', 12.5, null],
          ['"q"', 3, true],
          ['ligne1\nligne2', 0.0, false],
        ],
      );
      expect(
        texte,
        'a;"b;c";d\r\n'
        'x;12,50;\r\n'
        '"""q""";3;1\r\n'
        '"ligne1\nligne2";0,00;0\r\n',
      );
    });

    test('les octets commencent par la marque UTF-8 et contiennent les accents en UTF-8', () {
      final b = octetsCsv(['élève'], [
        ['Aïssatou'],
      ]);
      expect(b.sublist(0, 3), [0xEF, 0xBB, 0xBF]);
      expect(utf8.decode(b.sublist(3)), 'élève\r\nAïssatou\r\n');
      // « é » : deux octets en UTF-8 (C3 A9), jamais l'octet E9 de Windows-1252.
      expect(b.sublist(3, 5), [0xC3, 0xA9]);
    });

    test('valeurs : entier tel quel, décimal à deux décimales, oui/non, date, vide', () {
      expect(texteChampCsv(null), '');
      expect(texteChampCsv(14), '14');
      expect(texteChampCsv(-3.5), '-3,50');
      expect(texteChampCsv(15.333), '15,33');
      expect(texteChampCsv(true), '1');
      expect(texteChampCsv(false), '0');
      expect(texteChampCsv(DateTime(2026, 11, 5)), '2026-11-05');
      expect(texteChampCsv('2011-03-05'), '2011-03-05');
      expect(texteChampCsv(''), '');
    });

    test('une case sans note reste vide : jamais zéro', () {
      final texte = ecrireCsv(['matricule', 'note_sur_20'], [
        ['2026-0001', null],
        ['2026-0002', 0.0],
      ]);
      expect(texte, 'matricule;note_sur_20\r\n2026-0001;\r\n2026-0002;0,00\r\n');
    });

    test('une ligne trop courte ou trop longue est refusée', () {
      expect(() => ecrireCsv(['a', 'b'], [['x']]), throwsArgumentError);
      expect(() => ecrireCsv(['a'], [['x', 'y']]), throwsArgumentError);
    });

    test('un tableau sans ligne ne contient que les en-têtes', () {
      expect(ecrireCsv(['a', 'b'], []), 'a;b\r\n');
    });
  });

  group('formules neutralisées', () {
    test('=, @, tabulation et retour chariot en tête : apostrophe devant', () {
      expect(neutraliserFormule('=SUM(A1)'), "'=SUM(A1)");
      expect(neutraliserFormule('@x'), "'@x");
      expect(neutraliserFormule('\tx'), "'\tx");
      expect(neutraliserFormule('\rx'), "'\rx");
    });

    test('+ ou - suivi d\'autre chose que des chiffres : apostrophe devant', () {
      expect(neutraliserFormule("+cmd|' /C calc'!A0"), "'+cmd|' /C calc'!A0");
      expect(neutraliserFormule('-1+2'), "'-1+2");
      expect(neutraliserFormule('+HYPERLINK("http://x")'), "'+HYPERLINK(\"http://x\")");
    });

    test('numéros de téléphone, nombres négatifs et noms composés ne changent pas', () {
      expect(neutraliserFormule('+224 620 00 00 00'), '+224 620 00 00 00');
      expect(neutraliserFormule('-5'), '-5');
      expect(neutraliserFormule('-'), '-');
      expect(neutraliserFormule('Jean-Paul'), 'Jean-Paul');
      expect(neutraliserFormule('620 00 00 00'), '620 00 00 00');
      expect(neutraliserFormule(''), '');
    });

    test('appliquée à chaque texte écrit', () {
      final texte = ecrireCsv(['nom'], [
        ['=1+1'],
        ['O\'BRIEN'],
      ]);
      expect(texte, "nom\r\n'=1+1\r\nO'BRIEN\r\n");
    });
  });

  group('encodage', () {
    test('UTF-8 avec BOM : la marque disparaît', () {
      final f = lireCsv(octets('nom;prénom\r\nBARRY;Mamadou\r\n', bom: true));
      expect(textes(f), [
        ['nom', 'prénom'],
        ['BARRY', 'Mamadou'],
      ]);
    });

    test('UTF-8 sans BOM', () {
      expect(textes(lireCsv(octets('nom;prénom\nBARRY;Élodie'))), [
        ['nom', 'prénom'],
        ['BARRY', 'Élodie'],
      ]);
    });

    test('Windows-1252 (« CSV » d\'Excel en français) : accents et euro', () {
      // « Élève;€ » en Windows-1252 : É = C9, è = E8, € = 80.
      final b = Uint8List.fromList([0xC9, 0x6C, 0xE8, 0x76, 0x65, 0x3B, 0x80, 0x0D, 0x0A]);
      expect(decoderTexteCsv(b), 'Élève;€\r\n');
      expect(textes(lireCsv(b)), [
        ['Élève', '€'],
      ]);
    });

    test('UTF-16 avec BOM, petit et grand boutiste', () {
      const texte = 'nom;prénom\r\nA;B';
      final unites = texte.codeUnits;
      final petit = Uint8List.fromList([
        0xFF, 0xFE, //
        for (final u in unites) ...[u & 0xFF, u >> 8],
      ]);
      final grand = Uint8List.fromList([
        0xFE, 0xFF, //
        for (final u in unites) ...[u >> 8, u & 0xFF],
      ]);
      for (final b in [petit, grand]) {
        expect(textes(lireCsv(b)), [
          ['nom', 'prénom'],
          ['A', 'B'],
        ]);
      }
    });
  });

  group('séparateur', () {
    test('point-virgule, virgule et tabulation sont reconnus', () {
      expect(detecterSeparateurCsv('a;b;c\n1,2,3'), ';');
      expect(detecterSeparateurCsv('a,b,c\n1;2;3'), ',');
      expect(detecterSeparateurCsv('a\tb\tc'), '\t');
      expect(detecterSeparateurCsv('abc'), ';');
      expect(detecterSeparateurCsv('\n\na,b'), ',');
      expect(detecterSeparateurCsv('a;b,c'), ';', reason: 'égalité : le point-virgule');
    });

    test('un séparateur entre guillemets n\'est pas compté', () {
      expect(detecterSeparateurCsv('"a,b,c";d\n1;2'), ';');
      expect(textes(lireCsv(octets('"a,b";c\n1;2'))), [
        ['a,b', 'c'],
        ['1', '2'],
      ]);
    });

    test('le même tableau avec chaque séparateur donne les mêmes lignes', () {
      final attendu = [
        ['matricule', 'nom'],
        ['2026-0001', 'BARRY'],
      ];
      for (final s in [';', ',', '\t']) {
        expect(textes(lireCsv(octets('matricule${s}nom\r\n2026-0001${s}BARRY\r\n'))), attendu,
            reason: 'séparateur "$s"');
      }
    });
  });

  group('lecture', () {
    test('champs entre guillemets : séparateur, retour à la ligne et guillemets doublés', () {
      final f = lireCsv(octets('"a;b";"ligne1\nligne2";"il dit ""oui"""\r\nx;y;z\r\n'));
      expect(textes(f), [
        ['a;b', 'ligne1\nligne2', 'il dit "oui"'],
        ['x', 'y', 'z'],
      ]);
    });

    test('fins de ligne CRLF, LF et CR, dernière ligne sans fin de ligne', () {
      for (final fin in ['\r\n', '\n', '\r']) {
        final f = lireCsv(octets('a;b${fin}1;2${fin}3;4'));
        expect(textes(f), [
          ['a', 'b'],
          ['1', '2'],
          ['3', '4'],
        ], reason: 'fin de ligne ${fin.codeUnits}');
      }
    });

    test('cases vides conservées, espaces autour retirés', () {
      final f = lireCsv(octets('a;b;c\n 1 ;;3\n;;'));
      expect(textes(f), [
        ['a', 'b', 'c'],
        ['1', '', '3'],
        ['', '', ''],
      ]);
      expect(f.cellule(1, 1).vide, isTrue);
    });

    test('les nombres (point ou virgule) ont une valeur numérique, le texte reste du texte', () {
      final f = lireCsv(octets('12,5;12.5;-3;2026-0001;+224 620;007;1 000;=1+2\n'));
      expect(f.cellule(0, 0).nombre, 12.5);
      expect(f.cellule(0, 1).nombre, 12.5);
      expect(f.cellule(0, 2).nombre, -3.0);
      expect(f.cellule(0, 3).nombre, isNull, reason: 'matricule : du texte');
      expect(f.cellule(0, 3).texte, '2026-0001');
      expect(f.cellule(0, 4).nombre, isNull);
      expect(f.cellule(0, 5).texte, '007', reason: 'zéros en tête conservés dans le texte');
      expect(f.cellule(0, 6).nombre, isNull);
      // Une formule n'est jamais exécutée ni reconnue : du simple texte.
      expect(f.cellule(0, 7).texte, '=1+2');
      expect(f.cellule(0, 7).formule, isFalse);
      expect(f.cellule(0, 7).nombre, isNull);
    });

    test('un guillemet qui n\'est jamais refermé : erreur claire', () {
      expect(() => lireCsv(octets('a;b\n"abc;def')), erreurContenant('guillemet'));
    });

    test('fichier vide ou trop volumineux : erreur claire', () {
      expect(() => lireCsv(Uint8List(0)), erreurContenant('vide'));
      expect(() => lireCsv(Uint8List(tailleMaxCsv + 1)), erreurContenant('trop volumineux'));
    });

    test('la feuille porte le nom demandé', () {
      expect(lireCsv(octets('a'), nom: 'Élèves').nom, 'Élèves');
      expect(lireCsv(octets('a')).nom, 'CSV');
    });
  });

  group('aller-retour', () {
    test('ce qui est écrit se relit à l\'identique', () {
      final entetes = ['matricule', 'nom', 'note_sur_20', 'commentaire'];
      final lignes = <List<Object?>>[
        ['2026-0001', 'BARRY', 12.5, null],
        ['2026-0002', 'O\'Brien; "Jr"', null, 'ligne1\nligne2'],
        ['2026-0003', 'Éloïse', 0.0, 'été'],
      ];
      final f = lireCsv(octetsCsv(entetes, lignes));
      expect(textes(f), [
        entetes,
        ['2026-0001', 'BARRY', '12,50', ''],
        ['2026-0002', 'O\'Brien; "Jr"', '', 'ligne1\nligne2'],
        ['2026-0003', 'Éloïse', '0,00', 'été'],
      ]);
      expect(f.cellule(1, 2).nombre, 12.5);
      expect(f.cellule(2, 2).vide, isTrue, reason: 'pas de note : vide, pas zéro');
      expect(f.cellule(2, 2).nombre, isNull);
      expect(f.cellule(3, 2).nombre, 0.0);
    });
  });

  group('lireFichierTableur', () {
    test('un classeur Excel est lu comme un classeur', () {
      final xlsx = ecrireClasseur([
        const FeuilleEcrite('Élèves', [
          [CelluleEcrite('nom'), CelluleEcrite('prenom')],
          [CelluleEcrite('BARRY'), CelluleEcrite('Mamadou')],
        ]),
      ]);
      final lu = lireFichierTableur(xlsx);
      expect(lu.feuilles.single.nom, 'Élèves');
      expect(lu.feuilles.single.cellule(1, 0).texte, 'BARRY');
    });

    test('un texte est lu comme un CSV, quelle que soit l\'extension', () {
      final lu = lireFichierTableur(octets('nom;prenom\r\nBARRY;Mamadou\r\n', bom: true));
      expect(lu.feuilles.single.nom, 'CSV');
      expect(lu.feuilles.single.cellule(1, 1).texte, 'Mamadou');
    });

    test('un contenu qui n\'est ni l\'un ni l\'autre : message sur le classeur Excel', () {
      expect(() => lireFichierTableur(Uint8List.fromList([1, 2, 3, 4])),
          erreurContenant('n\'est pas un classeur Excel'));
      // Un PDF ou une image contient des octets de contrôle : jamais pris pour un CSV.
      final pdf = Uint8List.fromList([...utf8.encode('%PDF-1.7\n'), 0, 1, 2, 3, 0xFF]);
      expect(() => lireFichierTableur(pdf), erreurContenant('n\'est pas un classeur Excel'));
    });

    test('un fichier vide est refusé', () {
      expect(() => lireFichierTableur(Uint8List(0)), erreurContenant('vide'));
    });
  });
}
