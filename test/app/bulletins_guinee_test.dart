import 'package:flutter_test/flutter_test.dart';
import 'package:gesco/app/calcul_classe.dart';
import 'package:gesco/app/construire_bulletins.dart';
import 'package:gesco/app/services.dart';
import 'package:gesco/app/session.dart';
import 'package:gesco/data/gesco_database.dart';
import 'package:gesco/data/modeles_donnees.dart';
import 'package:gesco/documents/modele_bulletin.dart';
import 'package:gesco/documents/pdf_bulletin_guinee.dart';
import 'package:gesco/domain/calendrier.dart';
import 'package:gesco/domain/modeles.dart';
import 'package:gesco/domain/niveaux.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Données du bulletin « Modèle Guinée » construites par `construireBulletins`.
///
/// Collège (8e A, semestres avec compositions), deux matières de même
/// coefficient 2 : Maths et Français. Notes (sur 20) :
///
///            Oct   Nov   Déc        Jan (Compo 1)
///   Maths    14    10    absent     16
///   Français  -    12    dispensé   18
///
/// Primaire (3e A, compositions), mêmes matières :
///            Déc (Compo 1)   Mars (Compo 2)
///   Maths    12              16
///   Français dispensé        14
void main() {
  sqfliteFfiInit();

  late GescoDatabase gdb;
  late Services s;
  late int annee;

  const etablissement = Etablissement(
    nom: 'Complexe Scolaire Nialy',
    devise: 'Excellence – Rigueur – Qualité',
    ministere: 'MEPU-A',
    ire: 'CONAKRY',
    depDce: 'TOMBOLIA',
    ville: 'Conakry',
    titreSignataire: 'Le Directeur Général',
    couleurTableau: '#1F3A68',
  );

  setUp(() async {
    gdb = await GescoDatabase.ouvrir(
      fabrique: databaseFactoryFfi,
      chemin: inMemoryDatabasePath,
    );
    s = Services(gdb, session: Session.sansControle(), iterations: 2);
    annee = (await s.annees.creer('2026-2027', activer: true)).id;

    Future<void> classe(String nom, int code, Map<int, (Saisie, Saisie)> notes) async {
      final c = await s.classes.creer(anneeId: annee, nom: nom, niveauCode: code);
      final maths = await s.matieres.ajouter(classeId: c.id, nom: 'Maths', coefficient: 200);
      final francais = await s.matieres.ajouter(classeId: c.id, nom: 'Français', coefficient: 200);
      final insc = await s.eleves.inscrire(
        Eleve(matricule: '2026-$code', nom: 'BARRY', prenom: 'Oumou', sexe: 'F'),
        anneeId: annee,
        classeId: c.id,
      );
      for (final e in notes.entries) {
        await s.notes.enregistrer(
            inscriptionId: insc, matiereId: maths.id, mois: e.key, saisie: e.value.$1);
        await s.notes.enregistrer(
            inscriptionId: insc, matiereId: francais.id, mois: e.key, saisie: e.value.$2);
      }
    }

    // Collège : certaines cellules restent non saisies (octobre, Français).
    final college = await s.classes.creer(anneeId: annee, nom: '8e A', niveauCode: 8);
    final maths = await s.matieres.ajouter(classeId: college.id, nom: 'Maths', coefficient: 200);
    final francais =
        await s.matieres.ajouter(classeId: college.id, nom: 'Français', coefficient: 200);
    final insc = await s.eleves.inscrire(
      Eleve(matricule: '2026-0008', nom: 'BARRY', prenom: 'Oumou', sexe: 'F'),
      anneeId: annee,
      classeId: college.id,
    );
    Future<void> note(int matiere, int mois, Saisie saisie) => s.notes.enregistrer(
        inscriptionId: insc, matiereId: matiere, mois: mois, saisie: saisie);
    await note(maths.id, 10, const Saisie.valeur(1400));
    await note(maths.id, 11, const Saisie.valeur(1000));
    await note(maths.id, 12, const Saisie.absent());
    await note(maths.id, 1, const Saisie.valeur(1600));
    await note(francais.id, 11, const Saisie.valeur(1200));
    await note(francais.id, 12, const Saisie.dispense());
    await note(francais.id, 1, const Saisie.valeur(1800));

    // Primaire.
    await classe('3e A', 3, {
      12: (const Saisie.valeur(1200), const Saisie.dispense()),
      3: (const Saisie.valeur(1600), const Saisie.valeur(1400)),
    });
  });

  tearDown(() async => gdb.fermer());

  Future<CalculClasse> calcul(String nom) async {
    final calculs = await chargerToutesLesClasses(s, annee);
    return calculs.firstWhere((c) => c.classe.classe.nom == nom);
  }

  Bulletin bulletin(
    CalculClasse c,
    Portee portee,
    TypeBulletin type,
    String libelle, {
    Etablissement e = etablissement,
  }) =>
      construireBulletins(
        calcul: c,
        portee: portee,
        periodeLibelle: libelle,
        type: type,
        etablissement: e,
        anneeLibelle: '2026-2027',
      ).single;

  group('bulletin mensuel', () {
    test('novembre : notes, totaux et titre', () async {
      final b = bulletin(await calcul('8e A'), const Portee.mois(11), TypeBulletin.mensuel, 'Novembre');
      expect(b.titreGuinee, 'BULLETIN DE NOTES MENSUEL');
      expect(b.colonnes, isEmpty);
      expect([for (final l in b.lignes) l.note], [1000, 1200]);
      expect([for (final l in b.lignes) l.statut], ['', '']);
      // Moyenne : (10 × 2 + 12 × 2) / 4 = 11,00.
      expect(b.moyenne, 1100);
      final t = totauxGuinee(b);
      // Coefficients : 2 + 2 = 4. Points : 10 × 2 + 12 × 2 = 44,00 ; 44 / 4 = 11,00.
      expect(t.coefficients, 400);
      expect(t.points, 4400);
      expect(t.points / t.coefficients, closeTo(b.moyenne! / 100, 0.0001));
    });

    test('décembre : absent et dispensé sont écrits ABS et DISP, jamais 0', () async {
      final b = bulletin(await calcul('8e A'), const Portee.mois(12), TypeBulletin.mensuel, 'Décembre');
      expect([for (final l in b.lignes) l.note], [null, null]);
      expect([for (final l in b.lignes) l.statut], [statutAbsent, statutDispense]);
      expect(b.moyenne, isNull);
      final t = totauxGuinee(b);
      expect(t.coefficients, 0);
      expect(t.points, 0);
    });

    test('octobre : une note non saisie reste vide, sans statut', () async {
      final b = bulletin(await calcul('8e A'), const Portee.mois(10), TypeBulletin.mensuel, 'Octobre');
      expect([for (final l in b.lignes) l.note], [1400, null]);
      expect([for (final l in b.lignes) l.statut], ['', '']);
      // Seul Maths compte : moyenne 14,00, totaux : coefficient 2, points 28,00.
      expect(b.moyenne, 1400);
      final t = totauxGuinee(b);
      expect(t.coefficients, 200);
      expect(t.points, 2800);
    });

    test('l\'en-tête et le pied viennent de la fiche de l\'établissement', () async {
      final b = bulletin(await calcul('8e A'), const Portee.mois(11), TypeBulletin.mensuel, 'Novembre');
      expect(b.ministere, 'MEPU-A');
      expect(b.ire, 'CONAKRY');
      expect(b.depDce, 'TOMBOLIA');
      expect(b.ville, 'Conakry');
      expect(b.titreSignataire, 'Le Directeur Général');
      expect(b.couleurTableau, '#1F3A68');
      expect(b.devise, 'Excellence – Rigueur – Qualité');
      expect(b.drapeau, isNull);
    });
  });

  group('bulletin de semestre (collège)', () {
    test('colonnes : trois mois et la composition ; notes et moyennes de chaque colonne',
        () async {
      final c = await calcul('8e A');
      final s1 = c.calendrier.periodes.first;
      final b = bulletin(c, Portee.periode(s1), TypeBulletin.periodique, s1.libelle);
      expect(b.titreGuinee, 'BULLETIN DU SEMESTRE 1');
      expect(b.numeroPeriode, 1);
      expect(b.methode, MethodeCalcul.semestresCompo);
      expect([for (final k in b.colonnes) k.titre],
          ['Oct.', 'Nov.', 'Déc.', 'Compo 1\n(Janv.)']);
      // Moyennes des mois : octobre 14,00 ; novembre (10 + 12) / 2 = 11,00 ;
      // décembre aucune (absent et dispensé ne comptent pas) ; janvier
      // (16 + 18) / 2 = 17,00.
      expect([for (final k in b.colonnes) k.moyenne], [1400, 1100, null, 1700]);
      expect([for (final k in b.colonnes) k.rang], [1, 1, null, 1]);

      final maths = b.lignes[0];
      expect([for (final x in maths.detail) x.note], [1400, 1000, null, 1600]);
      expect([for (final x in maths.detail) x.statut], ['', '', statutAbsent, '']);
      final francais = b.lignes[1];
      expect([for (final x in francais.detail) x.note], [null, 1200, null, 1800]);
      expect([for (final x in francais.detail) x.statut], ['', '', statutDispense, '']);
    });

    test('moyennes du semestre calculées à la main', () async {
      final c = await calcul('8e A');
      final s1 = c.calendrier.periodes.first;
      final b = bulletin(c, Portee.periode(s1), TypeBulletin.periodique, s1.libelle);
      // Général : autres mois (octobre 14,00 ; novembre 11,00) -> moyenne 12,50 ;
      // (2 × 17,00 + 12,50) / 3 = 46,50 / 3 = 15,50.
      expect(b.moyenne, 1550);
      // Maths : autres mois 14 et 10 -> 12,00 ; (2 × 16 + 12) / 3 = 14,67.
      expect(b.lignes[0].note, 1467);
      // Français : autre mois 12 -> 12,00 ; (2 × 18 + 12) / 3 = 16,00.
      expect(b.lignes[1].note, 1600);
      final t = totauxGuinee(b);
      // Coefficients 2 + 2 ; points 14,67 × 2 + 16,00 × 2 = 61,34.
      expect(t.coefficients, 400);
      expect(t.points, 6134);
    });

    test('le semestre 2 n\'a pas encore de note : colonnes vides, rien comptée comme zéro',
        () async {
      final c = await calcul('8e A');
      final s2 = c.calendrier.periodes[1];
      final b = bulletin(c, Portee.periode(s2), TypeBulletin.periodique, s2.libelle);
      expect(b.titreGuinee, 'BULLETIN DU SEMESTRE 2');
      expect([for (final k in b.colonnes) k.titre],
          ['Févr.', 'Mars', 'Avr.', 'Mai', 'Compo 2\n(Juin)']);
      expect([for (final k in b.colonnes) k.moyenne], [null, null, null, null, null]);
      expect(b.moyenne, isNull);
      expect(b.lignes.every((l) => l.note == null), isTrue);
    });
  });

  group('bulletin annuel', () {
    test('collège : une colonne par semestre', () async {
      final c = await calcul('8e A');
      final b = bulletin(c, const Portee.annee(), TypeBulletin.annuel, 'Année scolaire');
      expect(b.titreGuinee, 'BULLETIN ANNUEL');
      expect([for (final k in b.colonnes) k.titre], ['Semestre 1', 'Semestre 2']);
      expect([for (final k in b.colonnes) k.moyenne], [1550, null]);
      // Année = moyenne des semestres notés : seul le semestre 1.
      expect(b.moyenne, 1550);
      expect([for (final x in b.lignes[0].detail) x.note], [1467, null]);
    });

    test('primaire : une colonne par composition, dispense signalée', () async {
      final c = await calcul('3e A');
      final b = bulletin(c, const Portee.annee(), TypeBulletin.annuel, 'Année scolaire');
      expect([for (final k in b.colonnes) k.titre],
          ['Compo 1 (décembre)', 'Compo 2 (mars)', 'Compo 3 (juin)']);
      // Compo 1 : Maths 12,00 seul (Français dispensé) ; compo 2 : (16 + 14) / 2 = 15,00.
      expect([for (final k in b.colonnes) k.moyenne], [1200, 1500, null]);
      // Année : (12,00 + 15,00) / 2 = 13,50.
      expect(b.moyenne, 1350);
      final francais = b.lignes[1];
      expect(francais.detail[0].note, isNull);
      expect(francais.detail[0].statut, statutDispense);
      expect(francais.detail[1].note, 1400);
    });
  });

  group('bulletin de composition (primaire)', () {
    test('composition 2 : titre, notes et pas de colonnes de détail', () async {
      final c = await calcul('3e A');
      final compo2 = c.calendrier.periodes[1];
      final b = bulletin(c, Portee.periode(compo2), TypeBulletin.periodique, compo2.libelle);
      expect(b.titreGuinee, 'BULLETIN DE COMPOSITION n° 2');
      expect(b.numeroPeriode, 2);
      expect(b.colonnes, isEmpty);
      expect([for (final l in b.lignes) l.note], [1600, 1400]);
      expect(b.moyenne, 1500);
      final t = totauxGuinee(b);
      // Coefficients 2 + 2 ; points 16 × 2 + 14 × 2 = 60,00 ; 60 / 4 = 15,00.
      expect(t.coefficients, 400);
      expect(t.points, 6000);
    });

    test('composition 1 : la dispense du Français est écrite DISP', () async {
      final c = await calcul('3e A');
      final compo1 = c.calendrier.periodes.first;
      final b = bulletin(c, Portee.periode(compo1), TypeBulletin.periodique, compo1.libelle);
      expect(b.titreGuinee, 'BULLETIN DE COMPOSITION n° 1');
      expect([for (final l in b.lignes) l.note], [1200, null]);
      expect([for (final l in b.lignes) l.statut], ['', statutDispense]);
      expect(b.moyenne, 1200);
    });
  });

  group('moyenne simple', () {
    test('coefficients ignorés : le bulletin le signale et les totaux suivent', () async {
      await s.calendriers.enregistrer(
        annee,
        Calendrier.semestresCompo.copyWith(ponderee: false),
        cycle: Cycle.college,
      );
      final c = await calcul('8e A');
      expect(c.calendrier.ponderee, isFalse);
      final b = bulletin(c, const Portee.mois(11), TypeBulletin.mensuel, 'Novembre');
      expect(b.ponderee, isFalse);
      final t = totauxGuinee(b);
      // Deux notes comptées chacune pour 1 : coefficients 2, points 10 + 12 = 22,00.
      expect(t.coefficients, 200);
      expect(t.points, 2200);
      expect(b.moyenne, 1100);
    });

    test('moyenne pondérée par défaut', () async {
      final b = bulletin(await calcul('8e A'), const Portee.mois(11), TypeBulletin.mensuel, 'Novembre');
      expect(b.ponderee, isTrue);
    });
  });

  group('couleur et champs par défaut', () {
    test('une fiche d\'établissement vierge donne les valeurs par défaut', () async {
      final b = bulletin(
        await calcul('8e A'),
        const Portee.mois(11),
        TypeBulletin.mensuel,
        'Novembre',
        e: const Etablissement(nom: 'École'),
      );
      expect(b.ministere, '');
      expect(b.titreSignataire, 'Le Directeur Général');
      expect(b.couleurTableau, '#C2258F');
    });
  });
}
