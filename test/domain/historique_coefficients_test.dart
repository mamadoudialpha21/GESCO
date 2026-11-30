import 'package:flutter_test/flutter_test.dart';
import 'package:gesco/domain/calendrier.dart';
import 'package:gesco/domain/historique_coefficients.dart';
import 'package:gesco/domain/modeles.dart';
import 'package:gesco/domain/moteur_resultats.dart';

DonneesEleve eleve(int id, Map<int, Map<int, int>> notes) => DonneesEleve(
      inscriptionId: id,
      nom: 'NOM$id',
      prenom: 'P$id',
      sexe: 'F',
      saisies: {
        for (final m in notes.entries)
          m.key: {for (final n in m.value.entries) n.key: Saisie.valeur(n.value)},
      },
    );

void main() {
  group('HistoriqueCoef : valeur de la matière mois par mois', () {
    test('sans historique, la même valeur toute l\'année', () {
      const h = HistoriqueCoef(coefficient: 400);
      expect(h.aUnHistorique, isFalse);
      for (final mois in [10, 11, 12, 1, 2, 3, 4, 5, 6]) {
        expect(h.auMois(mois), (coefficient: 400, facultative: false, archivee: false),
            reason: 'mois $mois');
      }
    });

    test('changement à partir de décembre : octobre et novembre gardent l\'ancien', () {
      final h = const HistoriqueCoef(coefficient: 400).aPartirDuRang(2, 800, false);
      expect(h.coefficient, 800);
      expect(h.anciennes, [const VersionCoef(jusquAuMois: 11, coefficient: 400)]);
      expect(h.auMois(10).coefficient, 400);
      expect(h.auMois(11).coefficient, 400);
      expect(h.auMois(12).coefficient, 800);
      expect(h.auMois(1).coefficient, 800);
      expect(h.auMois(6).coefficient, 800);
    });

    test('deux changements successifs : trois valeurs dans l\'année', () {
      // 4 jusqu'en novembre, 8 de décembre à février, 6 à partir de mars.
      final h = const HistoriqueCoef(coefficient: 400)
          .aPartirDuRang(2, 800, false)
          .aPartirDuRang(5, 600, false);
      expect(h.coefficient, 600);
      expect(h.anciennes, [
        const VersionCoef(jusquAuMois: 11, coefficient: 400),
        const VersionCoef(jusquAuMois: 2, coefficient: 800),
      ]);
      expect([for (final m in [10, 11, 12, 1, 2, 3, 4, 5, 6]) h.auMois(m).coefficient],
          [400, 400, 800, 800, 800, 600, 600, 600, 600]);
    });

    test('un changement placé avant un changement déjà prévu le remplace sur ses mois', () {
      // 4 jusqu'en novembre, puis 8 dès décembre ; on décide 6 dès janvier :
      // décembre garde 8, janvier à juin passent à 6.
      final h = const HistoriqueCoef(coefficient: 400)
          .aPartirDuRang(2, 800, false)
          .aPartirDuRang(3, 600, false);
      expect([for (final m in [10, 11, 12, 1, 2, 3, 4, 5, 6]) h.auMois(m).coefficient],
          [400, 400, 800, 600, 600, 600, 600, 600, 600]);
    });

    test('revenir à la valeur d\'origine dès octobre efface l\'historique', () {
      final h = const HistoriqueCoef(coefficient: 400)
          .aPartirDuRang(2, 800, false)
          .aPartirDuRang(0, 400, false);
      expect(h.aUnHistorique, isFalse);
      expect(h.coefficient, 400);
    });

    test('le caractère facultatif change lui aussi à partir d\'un mois', () {
      final h = const HistoriqueCoef(coefficient: 200).aPartirDuRang(3, 200, true);
      expect(h.auMois(12).facultative, isFalse);
      expect(h.auMois(1).facultative, isTrue);
      expect(h.auMois(1).coefficient, 200);
    });

    test('constantSur : vrai seulement si la valeur ne change pas sur les mois donnés', () {
      final h = const HistoriqueCoef(coefficient: 400).aPartirDuRang(2, 800, false);
      expect(h.constantSur([10, 11]), isTrue);
      expect(h.constantSur([12, 1, 2]), isTrue);
      expect(h.constantSur([10, 11, 12]), isFalse);
      expect(h.constantSur(const []), isTrue);
    });

    test('mois inconnu ou rang hors année : erreur claire', () {
      expect(() => rangDuMois(7), throwsArgumentError);
      expect(() => const HistoriqueCoef(coefficient: 400).aPartirDuRang(9, 100, false),
          throwsArgumentError);
      expect(() => const HistoriqueCoef(coefficient: 400).aPartirDuRang(-1, 100, false),
          throwsArgumentError);
    });

    test('archivage à partir d\'un mois : les mois d\'avant restent actifs', () {
      final h = const HistoriqueCoef(coefficient: 400).archiveeAPartirDuRang(2, true);
      expect(h.archivee, isTrue);
      expect(h.anciennes, [const VersionCoef(jusquAuMois: 11, coefficient: 400)]);
      expect(h.auMois(11).archivee, isFalse);
      expect(h.auMois(12).archivee, isTrue);
      expect(h.auMois(6).archivee, isTrue);
      expect(h.auMois(12).coefficient, 400, reason: 'le coefficient ne change pas');
      expect(h.archiveeSur([10, 11]), isFalse);
      expect(h.archiveeSur([11, 12]), isFalse, reason: 'novembre est encore actif');
      expect(h.archiveeSur([12, 1, 2]), isTrue);
      expect(h.archiveeSur(const []), isFalse);
    });

    test('restaurer dès le mois d\'archivage efface l\'historique', () {
      final h = const HistoriqueCoef(coefficient: 400)
          .archiveeAPartirDuRang(2, true)
          .archiveeAPartirDuRang(2, false);
      expect(h.aUnHistorique, isFalse);
      expect(h.archivee, isFalse);
    });

    test('restaurer plus tard garde les mois archivés entre les deux', () {
      // Archivée dès décembre, restaurée dès mars : décembre à février restent archivés.
      final h = const HistoriqueCoef(coefficient: 400)
          .archiveeAPartirDuRang(2, true)
          .archiveeAPartirDuRang(5, false);
      expect([for (final m in [10, 11, 12, 1, 2, 3, 4, 5, 6]) h.auMois(m).archivee],
          [false, false, true, true, true, false, false, false, false]);
    });

    test('un changement de coefficient garde l\'archivage de chaque mois', () {
      // Archivée dès janvier ; le coefficient passe de 4 à 8 dès décembre :
      // janvier à juin restent archivés, décembre n'est pas archivé.
      final h = const HistoriqueCoef(coefficient: 400)
          .archiveeAPartirDuRang(3, true)
          .aPartirDuRang(2, 800, false);
      expect(h.auMois(11), (coefficient: 400, facultative: false, archivee: false));
      expect(h.auMois(12), (coefficient: 800, facultative: false, archivee: false));
      expect(h.auMois(1), (coefficient: 800, facultative: false, archivee: true));
      expect(h.auMois(6), (coefficient: 800, facultative: false, archivee: true));
    });

    test('l\'archivage n\'est pas un changement de coefficient', () {
      final h = const HistoriqueCoef(coefficient: 400).archiveeAPartirDuRang(2, true);
      expect(h.constantSur([10, 11, 12, 1]), isTrue);
      expect(h.sansArchivage.aUnHistorique, isFalse);
      final avecChangement = h.aPartirDuRang(5, 600, false);
      expect(avecChangement.sansArchivage.anciennes,
          [const VersionCoef(jusquAuMois: 2, coefficient: 400)]);
    });

    test('MatiereCoef lit la valeur du mois', () {
      const m = MatiereCoef(
        id: 1,
        nom: 'Maths',
        coefficient: 800,
        anciennes: [VersionCoef(jusquAuMois: 11, coefficient: 400)],
      );
      expect(m.coefficientAu(11), 400);
      expect(m.coefficientAu(12), 800);
      expect(m.facultativeAu(12), isFalse);
    });
  });

  // Deux élèves, mêmes notes en octobre, novembre et décembre.
  //   A : Maths 15, Français 12, Anglais 10
  //   B : Maths 10, Français 16, Anglais 16
  // Coefficients d'origine : Maths 4, Français 3, Anglais 2 (total 9).
  final a = eleve(1, {
    1: {10: 1500, 11: 1500, 12: 1500},
    2: {10: 1200, 11: 1200, 12: 1200},
    3: {10: 1000, 11: 1000, 12: 1000},
  });
  final b = eleve(2, {
    1: {10: 1000, 11: 1000, 12: 1000},
    2: {10: 1600, 11: 1600, 12: 1600},
    3: {10: 1600, 11: 1600, 12: 1600},
  });

  const francais = MatiereCoef(id: 2, nom: 'Français', coefficient: 300);
  const anglais = MatiereCoef(id: 3, nom: 'Anglais', coefficient: 200);
  // Maths : coefficient 4 jusqu'en novembre, 8 à partir de décembre.
  const mathsChange = MatiereCoef(
    id: 1,
    nom: 'Maths',
    coefficient: 800,
    anciennes: [VersionCoef(jusquAuMois: 11, coefficient: 400)],
  );
  // Même matière, mais le coefficient 8 est appliqué à tous les mois (ancien
  // comportement : l'historique est ignoré).
  const mathsSansHistorique = MatiereCoef(id: 1, nom: 'Maths', coefficient: 800);

  MoteurResultats moteur(MatiereCoef maths) =>
      MoteurResultats(matieres: [maths, francais, anglais], eleves: [a, b]);

  group('moteur : un coefficient modifié en cours d\'année ne change pas les mois passés', () {
    test('moyennes d\'octobre et novembre : calculées avec l\'ancien coefficient 4', () {
      final m = moteur(mathsChange);
      // A : (15x4 + 12x3 + 10x2) / 9 = (60 + 36 + 20) / 9 = 116 / 9 = 12,888... -> 12,89
      // B : (10x4 + 16x3 + 16x2) / 9 = (40 + 48 + 32) / 9 = 120 / 9 = 13,333... -> 13,33
      for (final mois in [10, 11]) {
        expect(m.moyenneMois(a, mois), 1289, reason: 'A, mois $mois');
        expect(m.moyenneMois(b, mois), 1333, reason: 'B, mois $mois');
      }
    });

    test('moyenne de décembre : calculée avec le nouveau coefficient 8', () {
      final m = moteur(mathsChange);
      // A : (15x8 + 12x3 + 10x2) / 13 = (120 + 36 + 20) / 13 = 176 / 13 = 13,538... -> 13,54
      // B : (10x8 + 16x3 + 16x2) / 13 = (80 + 48 + 32) / 13 = 160 / 13 = 12,307... -> 12,31
      expect(m.moyenneMois(a, 12), 1354);
      expect(m.moyenneMois(b, 12), 1231);
    });

    test('rangs d\'octobre inchangés (B devant A), rangs de décembre avec le nouveau (A devant B)',
        () {
      final m = moteur(mathsChange);
      final octobre = {for (final r in m.resultats(const Portee.mois(10))) r.inscriptionId: r.rang};
      final decembre = {for (final r in m.resultats(const Portee.mois(12))) r.inscriptionId: r.rang};
      expect(octobre, {1: 2, 2: 1});
      expect(decembre, {1: 1, 2: 2});
    });

    test('contrôle : sans historique (ancien comportement), octobre aurait changé', () {
      final m = moteur(mathsSansHistorique);
      // Octobre recalculé avec Maths = 8 : A = 176 / 13 = 13,54 ; B = 160 / 13 = 12,31.
      expect(m.moyenneMois(a, 10), 1354);
      expect(m.moyenneMois(b, 10), 1231);
      final octobre = {for (final r in m.resultats(const Portee.mois(10))) r.inscriptionId: r.rang};
      expect(octobre, {1: 1, 2: 2}, reason: 'les rangs d\'octobre se seraient inversés');
    });

    test('premier trimestre : moyenne des moyennes mensuelles, chacune avec son coefficient', () {
      final m = moteur(mathsChange);
      // A : (12,89 + 12,89 + 13,54) / 3 = 39,32 / 3 = 13,106... -> 13,11
      // B : (13,33 + 13,33 + 12,31) / 3 = 38,97 / 3 = 12,99
      expect(m.moyenneTrimestre(a, 1), 1311);
      expect(m.moyenneTrimestre(b, 1), 1299);
    });

    test('note de la matière : indépendante du coefficient', () {
      final m = moteur(mathsChange);
      // Maths de A au premier trimestre : (15 + 15 + 15) / 3 = 15,00
      expect(m.noteMatiereTrimestre(a, 1, 1), 1500);
    });
  });

  group('moteur : matière facultative à partir d\'un mois', () {
    // Anglais compte jusqu'en novembre, devient facultative (hors moyenne) dès décembre.
    const anglaisFacultatifDesDecembre = MatiereCoef(
      id: 3,
      nom: 'Anglais',
      coefficient: 200,
      facultative: true,
      anciennes: [VersionCoef(jusquAuMois: 11, coefficient: 200)],
    );
    const maths = MatiereCoef(id: 1, nom: 'Maths', coefficient: 400);

    test('octobre garde l\'anglais dans la moyenne, décembre l\'en exclut', () {
      final m = MoteurResultats(
        matieres: [maths, francais, anglaisFacultatifDesDecembre],
        eleves: [a, b],
      );
      // Octobre, A : (15x4 + 12x3 + 10x2) / 9 = 116 / 9 = 12,89
      expect(m.moyenneMois(a, 10), 1289);
      // Décembre, A, sans l'anglais : (15x4 + 12x3) / 7 = 96 / 7 = 13,714... -> 13,71
      expect(m.moyenneMois(a, 12), 1371);
    });

    test('moisIncomplet suit le caractère facultatif du mois', () {
      final sansAnglaisEnOctobre = eleve(3, {
        1: {10: 1500, 12: 1500},
        2: {10: 1200, 12: 1200},
      });
      final m = MoteurResultats(
        matieres: [maths, francais, anglaisFacultatifDesDecembre],
        eleves: [sansAnglaisEnOctobre],
      );
      expect(m.moisIncomplet(sansAnglaisEnOctobre, 10), isTrue,
          reason: 'l\'anglais comptait encore en octobre');
      expect(m.moisIncomplet(sansAnglaisEnOctobre, 12), isFalse,
          reason: 'l\'anglais est facultatif depuis décembre');
    });
  });

  group('moteur : matière archivée à partir d\'un mois', () {
    // Anglais (coefficient 2) est archivée à partir de décembre ; elle a pourtant
    // des notes en décembre dans le jeu de données : elles ne comptent plus.
    const anglaisArchiveeDesDecembre = MatiereCoef(
      id: 3,
      nom: 'Anglais',
      coefficient: 200,
      archivee: true,
      anciennes: [VersionCoef(jusquAuMois: 11, coefficient: 200)],
    );
    const maths = MatiereCoef(id: 1, nom: 'Maths', coefficient: 400);
    final m = MoteurResultats(
      matieres: [maths, francais, anglaisArchiveeDesDecembre],
      eleves: [a, b],
    );

    test('octobre et novembre : l\'anglais compte, les moyennes ne changent pas', () {
      // A : (15x4 + 12x3 + 10x2) / 9 = 116 / 9 = 12,888... -> 12,89
      // B : (10x4 + 16x3 + 16x2) / 9 = 120 / 9 = 13,333... -> 13,33
      for (final mois in [10, 11]) {
        expect(m.moyenneMois(a, mois), 1289, reason: 'A, mois $mois');
        expect(m.moyenneMois(b, mois), 1333, reason: 'B, mois $mois');
      }
    });

    test('décembre : l\'anglais n\'est plus attendu, il sort de la moyenne', () {
      // A : (15x4 + 12x3) / (4 + 3) = 96 / 7 = 13,714... -> 13,71
      // B : (10x4 + 16x3) / 7 = 88 / 7 = 12,571... -> 12,57
      expect(m.moyenneMois(a, 12), 1371);
      expect(m.moyenneMois(b, 12), 1257);
    });

    test('rangs : octobre inchangé (B devant A), décembre sans l\'anglais (A devant B)', () {
      final octobre = {for (final r in m.resultats(const Portee.mois(10))) r.inscriptionId: r.rang};
      final decembre = {for (final r in m.resultats(const Portee.mois(12))) r.inscriptionId: r.rang};
      expect(octobre, {1: 2, 2: 1});
      expect(decembre, {1: 1, 2: 2});
    });

    test('une matière archivée ne rend plus le mois incomplet', () {
      final sansAnglais = eleve(3, {
        1: {10: 1500, 12: 1500},
        2: {10: 1200, 12: 1200},
      });
      final mo = MoteurResultats(
        matieres: [maths, francais, anglaisArchiveeDesDecembre],
        eleves: [sansAnglais],
      );
      expect(mo.moisIncomplet(sansAnglais, 10), isTrue,
          reason: 'l\'anglais était encore attendu en octobre');
      expect(mo.moisIncomplet(sansAnglais, 12), isFalse,
          reason: 'l\'anglais est archivé depuis décembre');
    });

    test('contrôle : sans archivage, décembre garde l\'anglais', () {
      const anglais = MatiereCoef(id: 3, nom: 'Anglais', coefficient: 200);
      final mo = MoteurResultats(matieres: [maths, francais, anglais], eleves: [a, b]);
      // A : (15x4 + 12x3 + 10x2) / 9 = 12,89
      expect(mo.moyenneMois(a, 12), 1289);
    });
  });
}
