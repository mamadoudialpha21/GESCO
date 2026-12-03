import 'package:flutter_test/flutter_test.dart';
import 'package:gesco/domain/calendrier.dart';
import 'package:gesco/domain/modeles.dart';
import 'package:gesco/domain/moteur_resultats.dart';
import 'package:gesco/domain/niveaux.dart';
import 'package:gesco/domain/statistiques.dart';

/// Formule de la moyenne de semestre (collège et lycée) : A, B et C.
///
/// Toutes les valeurs attendues sont calculées à la main dans le commentaire
/// qui précède l'assertion, en centièmes (1556 = 15,56) ; les arrondis se font
/// au centième, demi vers le haut. Le semestre 1 compte octobre, novembre,
/// décembre + la composition 1 (janvier) ; le semestre 2, février, mars, avril,
/// mai + la composition 2 (juin) ; la composition compte double.
const maths = MatiereCoef(id: 1, nom: 'Maths', coefficient: 100);
const francais = MatiereCoef(id: 2, nom: 'Français', coefficient: 100);

ConfigResultats config(FormuleSemestre f, {bool exiger = false}) =>
    ConfigResultats.defaut.avecRegles(formuleSemestre: f, exigerPeriodeComplete: exiger);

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
  FormuleSemestre f, {
  List<MatiereCoef> matieres = const [maths],
  Calendrier calendrier = Calendrier.semestresCompo,
  bool exiger = false,
}) =>
    MoteurResultats(
      matieres: matieres,
      eleves: eleves,
      calendrier: calendrier,
      config: config(f, exiger: exiger),
    );

void main() {
  final cal = Calendrier.semestresCompo;
  final s1 = Portee.periode(cal.periodes[0]);
  final s2 = Portee.periode(cal.periodes[1]);
  const annee = Portee.annee();

  group('réglage : codes et enregistrement', () {
    test('trois formules, A par défaut', () {
      expect(FormuleSemestre.values.map((f) => f.code), ['A', 'B', 'C']);
      expect(ConfigResultats.defaut.formuleSemestre, FormuleSemestre.a);
      expect(FormuleSemestre.depuisCode('B'), FormuleSemestre.b);
      expect(() => FormuleSemestre.depuisCode('Z'), throwsFormatException);
    });

    test('la formule est écrite dans la configuration et relue à l\'identique', () {
      for (final f in FormuleSemestre.values) {
        final relue = ConfigResultats.fromJsonString(config(f).toJsonString());
        expect(relue.formuleSemestre, f);
        expect(relue.toJsonString(), config(f).toJsonString());
      }
      expect(config(FormuleSemestre.c).toJson()['formuleSemestre'], 'C');
    });

    test('une configuration sans formule (année existante) se lit en formule A', () {
      final ancien = Map<String, dynamic>.of(ConfigResultats.defaut.toJson())
        ..remove('formuleSemestre');
      expect(ancien.containsKey('formuleSemestre'), isFalse);
      expect(ConfigResultats.fromJson(ancien).formuleSemestre, FormuleSemestre.a);
    });

    test('changer la formule ne touche pas aux seuils, et inversement', () {
      final base = ConfigResultats.defaut.avecRegles(absenceEgaleZero: true);
      final avecC = base.avecRegles(formuleSemestre: FormuleSemestre.c);
      expect(avecC.absenceEgaleZero, isTrue);
      expect(avecC.seuilAdmission, base.seuilAdmission);
      expect(avecC.formuleSemestre, FormuleSemestre.c);
      final sansRien = avecC.avecRegles(exigerPeriodeComplete: true);
      expect(sansRien.formuleSemestre, FormuleSemestre.c);
    });
  });

  group('exemple de contrôle : composition 18, mois 14 ; 15,33 ; 16', () {
    // Une matière : la moyenne d'un mois est la note.
    // Autres mois : 14,00 + 15,33 + 16,00 = 45,33 ; leur moyenne = 45,33 / 3 = 15,11.
    //   A = (2 x 18,00 + 15,11) / 3 = 51,11 / 3 = 17,0367 -> 17,04
    //   B = (2 x 18,00 + 45,33) / 5 = 81,33 / 5 = 16,266 -> 16,27
    //   C = (2 x 18,00 + 45,33) / 3 = 81,33 / 3 = 27,11
    final e = eleve(1, {
      1: notes({10: 1400, 11: 1533, 12: 1600, 1: 1800}),
    });

    test('formule A : 17,04', () {
      expect(moteur([e], FormuleSemestre.a).moyenne(e, s1), 1704);
    });

    test('formule B : 16,27', () {
      expect(moteur([e], FormuleSemestre.b).moyenne(e, s1), 1627);
    });

    test('formule C : 27,11, sans troncature à 20', () {
      expect(moteur([e], FormuleSemestre.c).moyenne(e, s1), 2711);
    });

    test('la formule ne change pas la moyenne d\'un mois', () {
      for (final f in FormuleSemestre.values) {
        final m = moteur([e], f);
        expect(m.moyenne(e, Portee.mois(11)), 1533, reason: f.code);
        expect(m.moyenne(e, Portee.mois(1)), 1800, reason: f.code);
      }
    });
  });

  group('deux matières, deux semestres, l\'année', () {
    // Deux matières de coefficient 1 : la moyenne d'un mois = (maths + français) / 2.
    //   Octobre 13,00 ; novembre 11,00 ; décembre 14,00 ; janvier 17,00 (compo 1)
    //   Février 12,00 ; mars 12,00 ; avril 10,00 ; mai 14,00 ; juin 15,00 (compo 2)
    //
    // Semestre 1 : autres mois 13 + 11 + 14 = 38,00 ; compo 17,00
    //   A : moyenne des autres = 12,67 ; (2 x 17 + 12,67) / 3 = 46,67 / 3 = 15,56
    //   B : (34 + 38) / 5 = 72 / 5 = 14,40
    //   C : (34 + 38) / 3 = 72 / 3 = 24,00
    // Semestre 2 : autres mois 12 + 12 + 10 + 14 = 48,00 ; compo 15,00
    //   A : moyenne des autres = 12,00 ; (2 x 15 + 12) / 3 = 14,00
    //   B : (30 + 48) / 6 = 78 / 6 = 13,00
    //   C : (30 + 48) / 3 = 78 / 3 = 26,00
    // Année = (S1 + S2) / 2, à partir des moyennes de semestre arrondies :
    //   A : (15,56 + 14,00) / 2 = 14,78   B : (14,40 + 13,00) / 2 = 13,70
    //   C : (24,00 + 26,00) / 2 = 25,00
    final e = eleve(1, {
      1: notes({10: 1200, 11: 1000, 12: 1500, 1: 1600, 2: 1100, 3: 1400, 4: 900, 5: 1300, 6: 1400}),
      2: notes({10: 1400, 11: 1200, 12: 1300, 1: 1800, 2: 1300, 3: 1000, 4: 1100, 5: 1500, 6: 1600}),
    });
    const deux = [maths, francais];

    test('moyennes des mois : identiques pour les trois formules', () {
      const attendu = {10: 1300, 11: 1100, 12: 1400, 1: 1700, 2: 1200, 3: 1200, 4: 1000, 5: 1400, 6: 1500};
      for (final f in FormuleSemestre.values) {
        final m = moteur([e], f, matieres: deux);
        attendu.forEach((mois, v) => expect(m.moyenneMois(e, mois), v, reason: '${f.code} mois $mois'));
      }
    });

    test('formule A : 15,56 ; 14,00 ; année 14,78 (comportement historique)', () {
      final m = moteur([e], FormuleSemestre.a, matieres: deux);
      expect(m.moyenne(e, s1), 1556);
      expect(m.moyenne(e, s2), 1400);
      expect(m.moyenne(e, annee), 1478);
    });

    test('formule B : 14,40 ; 13,00 ; année 13,70', () {
      final m = moteur([e], FormuleSemestre.b, matieres: deux);
      expect(m.moyenne(e, s1), 1440);
      expect(m.moyenne(e, s2), 1300);
      expect(m.moyenne(e, annee), 1370);
    });

    test('formule C : 24,00 ; 26,00 ; année 25,00', () {
      final m = moteur([e], FormuleSemestre.c, matieres: deux);
      expect(m.moyenne(e, s1), 2400);
      expect(m.moyenne(e, s2), 2600);
      expect(m.moyenne(e, annee), 2500);
    });

    test('note d\'une matière : même formule, matière par matière', () {
      // Maths S1 : compo 16,00 ; autres 12 + 10 + 15 = 37,00
      //   A : (32 + 12,33) / 3 = 14,78   B : (32 + 37) / 5 = 13,80   C : (32 + 37) / 3 = 23,00
      // Maths S2 : compo 14,00 ; autres 11 + 14 + 9 + 13 = 47,00
      //   B : (28 + 47) / 6 = 12,50      C : (28 + 47) / 3 = 25,00
      // Maths année : B (13,80 + 12,50) / 2 = 13,15      C (23,00 + 25,00) / 2 = 24,00
      final a = moteur([e], FormuleSemestre.a, matieres: deux);
      final b = moteur([e], FormuleSemestre.b, matieres: deux);
      final c = moteur([e], FormuleSemestre.c, matieres: deux);
      expect(a.noteMatiere(e, 1, s1), 1478);
      expect(b.noteMatiere(e, 1, s1), 1380);
      expect(c.noteMatiere(e, 1, s1), 2300);
      expect(b.noteMatiere(e, 1, s2), 1250);
      expect(c.noteMatiere(e, 1, s2), 2500);
      expect(b.noteMatiere(e, 1, annee), 1315);
      expect(c.noteMatiere(e, 1, annee), 2400);
    });

    test('valeurs maximales : A et B restent sur 20, C monte à 33,33 puis 40,00', () {
      // Tous les mois et les compositions à 20,00.
      //   S1 : A 20,00 ; B (40 + 60) / 5 = 20,00 ; C (40 + 60) / 3 = 33,33
      //   S2 : A 20,00 ; B (40 + 80) / 6 = 20,00 ; C (40 + 80) / 3 = 40,00
      final plein = eleve(1, {
        1: notes({for (final mois in [10, 11, 12, 1, 2, 3, 4, 5, 6]) mois: 2000}),
      });
      for (final f in [FormuleSemestre.a, FormuleSemestre.b]) {
        final m = moteur([plein], f);
        expect(m.moyenne(plein, s1), 2000, reason: f.code);
        expect(m.moyenne(plein, s2), 2000, reason: f.code);
        expect(m.moyenne(plein, annee), 2000, reason: f.code);
      }
      final c = moteur([plein], FormuleSemestre.c);
      expect(c.moyenne(plein, s1), 3333);
      expect(c.moyenne(plein, s2), 4000);
      // Année C : (33,33 + 40,00) / 2 = 36,665 -> 36,67 (demi vers le haut).
      expect(c.moyenne(plein, annee), 3667);
    });
  });

  group('notes manquantes : jamais comptées pour zéro', () {
    // Une matière. Octobre 13,00 ; novembre manquant ; décembre 14,00 ; janvier 17,00.
    final sansNovembre = eleve(1, {
      1: notes({10: 1300, 12: 1400, 1: 1700}),
    });
    // Novembre absent : même résultat qu'un mois non saisi.
    final novembreAbsent = eleve(2, {
      1: {10: const Saisie.valeur(1300), 11: const Saisie.absent(), 12: const Saisie.valeur(1400), 1: const Saisie.valeur(1700)},
    });

    test('formule A : moyenne des mois présents (octobre et décembre)', () {
      // (13 + 14) / 2 = 13,50 ; (2 x 17 + 13,50) / 3 = 47,50 / 3 = 15,83
      final m = moteur([sansNovembre, novembreAbsent], FormuleSemestre.a);
      expect(m.moyenne(sansNovembre, s1), 1583);
      expect(m.moyenne(novembreAbsent, s1), 1583);
      expect(m.incomplet(sansNovembre, s1), isTrue);
    });

    test('formule B : le diviseur suit les mois présents, 2 + 2 = 4', () {
      // (2 x 17 + 13 + 14) / (2 + 2) = 61 / 4 = 15,25 : pas 61 / 5 = 12,20, qui
      // reviendrait à compter novembre pour zéro.
      final m = moteur([sansNovembre, novembreAbsent], FormuleSemestre.b);
      expect(m.moyenne(sansNovembre, s1), 1525);
      expect(m.moyenne(novembreAbsent, s1), 1525);
      expect(m.incomplet(sansNovembre, s1), isTrue);
    });

    test('formule C : diviseur fixe, donc pas de moyenne tant qu\'il manque une partie', () {
      // 61 / 3 = 20,33 serait faux (novembre compté pour zéro) : aucune moyenne.
      final m = moteur([sansNovembre, novembreAbsent], FormuleSemestre.c);
      expect(m.moyenne(sansNovembre, s1), isNull);
      expect(m.moyenne(novembreAbsent, s1), isNull);
      expect(m.incomplet(sansNovembre, s1), isTrue);
      expect(m.resultats(s1).every((r) => r.moyenne == null && r.rang == null), isTrue);
    });

    test('composition manquante : A et B se rabattent sur la moyenne des mois, C ne calcule pas', () {
      // Octobre 12,00 ; novembre 10,00 ; décembre 15,00 : 37 / 3 = 12,33.
      final sansCompo = eleve(1, {
        1: notes({10: 1200, 11: 1000, 12: 1500}),
      });
      expect(moteur([sansCompo], FormuleSemestre.a).moyenne(sansCompo, s1), 1233);
      expect(moteur([sansCompo], FormuleSemestre.b).moyenne(sansCompo, s1), 1233);
      expect(moteur([sansCompo], FormuleSemestre.c).moyenne(sansCompo, s1), isNull);
    });

    test('composition seule : A et B donnent la composition, C ne calcule pas', () {
      final seule = eleve(1, {
        1: notes({1: 1700}),
      });
      expect(moteur([seule], FormuleSemestre.a).moyenne(seule, s1), 1700);
      expect(moteur([seule], FormuleSemestre.b).moyenne(seule, s1), 1700);
      expect(moteur([seule], FormuleSemestre.c).moyenne(seule, s1), isNull);
    });

    test('aucune note : aucune moyenne, pour les trois formules', () {
      final vide = eleve(1, {});
      for (final f in FormuleSemestre.values) {
        final m = moteur([vide], f);
        expect(m.moyenne(vide, s1), isNull, reason: f.code);
        expect(m.moyenne(vide, annee), isNull, reason: f.code);
      }
    });

    test('« exiger tous les mois » : pas de moyenne de semestre avec A ni B', () {
      for (final f in [FormuleSemestre.a, FormuleSemestre.b]) {
        final m = moteur([sansNovembre], f, exiger: true);
        expect(m.moyenne(sansNovembre, s1), isNull, reason: f.code);
      }
    });

    test('un seul semestre calculable : l\'année se calcule sur ce semestre', () {
      // Formule B, semestre 1 seul : (2 x 17 + 13 + 11 + 14) / 5 = 14,40 ; année = 14,40.
      final s1seul = eleve(1, {
        1: notes({10: 1300, 11: 1100, 12: 1400, 1: 1700}),
      });
      final m = moteur([s1seul], FormuleSemestre.b);
      expect(m.moyenne(s1seul, s1), 1440);
      expect(m.moyenne(s1seul, annee), 1440);
      expect(m.anneeIncomplete(s1seul), isTrue);
    });
  });

  group('échelle : moyennes qui peuvent dépasser 20', () {
    final e = eleve(1, {
      1: notes({10: 1300, 11: 1100, 12: 1400, 1: 1700, 2: 1200, 3: 1200, 4: 1000, 5: 1400, 6: 1500}),
    });

    test('formules A et B : jamais d\'échelle dépassable', () {
      for (final f in [FormuleSemestre.a, FormuleSemestre.b]) {
        final m = moteur([e], f);
        expect(m.echelleDepassable(Portee.mois(10)), isFalse, reason: f.code);
        expect(m.echelleDepassable(s1), isFalse, reason: f.code);
        expect(m.echelleDepassable(s2), isFalse, reason: f.code);
        expect(m.echelleDepassable(annee), isFalse, reason: f.code);
      }
    });

    test('formule C : les semestres et l\'année, pas les mois', () {
      final m = moteur([e], FormuleSemestre.c);
      for (final mois in [10, 11, 12, 1, 2, 3, 4, 5, 6]) {
        expect(m.echelleDepassable(Portee.mois(mois)), isFalse, reason: 'mois $mois');
      }
      expect(m.echelleDepassable(s1), isTrue);
      expect(m.echelleDepassable(s2), isTrue);
      expect(m.echelleDepassable(annee), isTrue);
    });

    test('formule C : sans effet sur les calendriers sans composition', () {
      final c = config(FormuleSemestre.c);
      for (final calendrier in [
        Calendrier.trimestres,
        Calendrier.semestres,
        Calendrier.compositions,
        Calendrier.pourCycle(Cycle.primaire),
        Calendrier.pourCycle(Cycle.maternelle),
      ]) {
        expect(moyennesPeuventDepasserVingt(c, calendrier, const Portee.annee()), isFalse,
            reason: calendrier.descriptionCourte);
        for (final p in calendrier.periodes) {
          expect(moyennesPeuventDepasserVingt(c, calendrier, Portee.periode(p)), isFalse,
              reason: '${calendrier.descriptionCourte} ${p.libelle}');
        }
      }
      expect(moyennesPeuventDepasserVingt(c, Calendrier.semestresCompo, const Portee.annee()), isTrue);
    });

    test('formule A ou B : mention et décision calculées comme avant', () {
      // Autres mois 13 + 11 + 14 = 38,00 ; composition 17,00.
      // A : S1 = (34 + 12,67) / 3 = 15,56 -> « Bien » (14 à 15,99), décision non vide.
      // B : S1 = (34 + 38) / 5 = 14,40 -> « Bien ».
      final a = moteur([e], FormuleSemestre.a).resultats(s1).single;
      expect(a.moyenne, 1556);
      expect(a.mention, 'Bien');
      expect(a.decision, isNotEmpty);
      final b = moteur([e], FormuleSemestre.b).resultats(s1).single;
      expect(b.moyenne, 1440);
      expect(b.mention, 'Bien');
      expect(b.decision, isNotEmpty);
    });

    test('formule C : moyenne non tronquée, ni mention ni décision au semestre et à l\'année', () {
      final m = moteur([e], FormuleSemestre.c);
      // S1 : autres 13 + 11 + 14 = 38 ; (34 + 38) / 3 = 24,00.
      final r1 = m.resultats(s1).single;
      expect(r1.moyenne, 2400);
      expect(r1.mention, '');
      expect(r1.decision, '');
      final ra = m.resultats(annee).single;
      expect(ra.moyenne, isNotNull);
      expect(ra.moyenne! > 2000, isTrue);
      expect(ra.mention, '');
      expect(ra.decision, '');
    });

    test('formule C : un mois garde sa mention et sa décision (il est sur 20)', () {
      final r = moteur([e], FormuleSemestre.c).resultats(Portee.mois(10)).single;
      expect(r.moyenne, 1300);
      expect(r.mention, 'Assez bien');
      expect(r.decision, isNotEmpty);
    });

    test('formule C : le classement par mérite reste valable', () {
      // Élève 2 : toutes les notes à 10,00 -> S1 = (2 x 10 + 30) / 3 = 16,67.
      final faible = eleve(2, {
        1: notes({10: 1000, 11: 1000, 12: 1000, 1: 1000}),
      });
      final fort = eleve(1, {
        1: notes({10: 1300, 11: 1100, 12: 1400, 1: 1700}),
      });
      final r = moteur([faible, fort], FormuleSemestre.c).resultats(s1);
      final parId = {for (final x in r) x.inscriptionId: x};
      expect(parId[1]!.moyenne, 2400);
      expect(parId[2]!.moyenne, 1667);
      expect(parId[1]!.rang, 1);
      expect(parId[2]!.rang, 2);
    });
  });

  group('statistiques de classe', () {
    final fort = eleve(1, {
      1: notes({10: 1300, 11: 1100, 12: 1400, 1: 1700}),
    });
    final faible = eleve(2, {
      1: notes({10: 1000, 11: 1000, 12: 1000, 1: 1000}),
    });

    test('formule A : admis et taux calculés sur le seuil de 10', () {
      // S1 : fort = 15,56 -> A = (34 + 12,67) / 3 ; calcul : 46,67 / 3 = 15,56 ;
      //      faible = (20 + 10) / 3 = 10,00 : admis (seuil inclus).
      final m = moteur([fort, faible], FormuleSemestre.a);
      final stats = calculerStats(
        eleves: [fort, faible],
        resultats: m.resultats(s1),
        config: m.config,
        seuilsApplicables: !m.echelleDepassable(s1),
      );
      expect(stats.seuilsApplicables, isTrue);
      expect(stats.evalues, 2);
      expect(stats.admis, 2);
      expect(stats.nonAdmis, 0);
      expect(stats.tauxReussiteCentiemes, 10000);
      // (15,56 + 10,00) / 2 = 12,78
      expect(stats.moyenneClasse, 1278);
    });

    test('formule C : moyenne de classe sans seuil, ni admis ni taux ni mention', () {
      // S1 : fort = 24,00 ; faible = (20 + 30) / 3 = 16,67.
      // Moyenne de la classe : (24,00 + 16,67) / 2 = 20,335 -> 20,34 (demi vers le haut).
      final m = moteur([fort, faible], FormuleSemestre.c);
      final stats = calculerStats(
        eleves: [fort, faible],
        resultats: m.resultats(s1),
        config: m.config,
        seuilsApplicables: !m.echelleDepassable(s1),
      );
      expect(stats.seuilsApplicables, isFalse);
      expect(stats.evalues, 2);
      expect(stats.meilleureMoyenne, 2400);
      expect(stats.plusFaibleMoyenne, 1667);
      expect(stats.moyenneClasse, 2034);
      expect(stats.admis, 0);
      expect(stats.nonAdmis, 0);
      expect(stats.tauxReussiteCentiemes, isNull);
      expect(stats.repartitionMentions[sansMention], 2);
    });
  });
}
