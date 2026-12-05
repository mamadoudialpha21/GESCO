// Parcours complet d'un établissement qui démarre GESCO sur une base vide :
// établissement, année, classe, matières et coefficients, élèves, fiche de notes,
// saisie (absent, dispensé, case vide), classement et statistiques, bulletins,
// exports Excel / CSV / PDF, sauvegarde, réouverture, restauration, nouvelle année.
//
// Chaque résultat attendu est calculé à la main (voir le commentaire du jeu de
// données) : le test ne recopie pas le code qu'il vérifie.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gesco/app/calcul_classe.dart';
import 'package:gesco/app/construire_bulletins.dart';
import 'package:gesco/app/construire_classement.dart';
import 'package:gesco/app/construire_fiches_notes.dart';
import 'package:gesco/app/gestion_base_app.dart';
import 'package:gesco/data/modeles_donnees.dart';
import 'package:gesco/documents/elements_pdf.dart';
import 'package:gesco/documents/modele_bulletin.dart';
import 'package:gesco/documents/pdf_bulletin.dart';
import 'package:gesco/documents/pdf_classement.dart';
import 'package:gesco/documents/pdf_fiche_notes.dart';
import 'package:gesco/documents/styles_bulletin.dart';
import 'package:gesco/domain/calendrier.dart' show Portee;
import 'package:gesco/domain/modeles.dart';
import 'package:gesco/import_export/export_csv.dart';
import 'package:gesco/import_export/service_export.dart';
import 'package:gesco/tableur/classeur.dart';
import 'package:gesco/tableur/csv.dart';
import 'package:gesco/tableur/xlsx.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../documents/exemples.dart' show polices;

// ---------------------------------------------------------------------------
// Jeu de données : classe « 10e A », octobre (mois 10), trois matières.
//
//   Mathématiques coefficient 4, Français coefficient 3, Anglais coefficient 2.
//
//   BARRY Mamadou  : maths 12, français 15, anglais 10 (corrigé : 8 puis 10)
//        (12×4 + 15×3 + 10×2) / 9 = 113 / 9 = 12,5556  → 12,56
//   DIALLO Aminata : maths 15, français 13, anglais 17
//        (60 + 39 + 34) / 9 = 133 / 9 = 14,7778        → 14,78
//   CAMARA Fatou   : maths ABSENTE, français 16, anglais 14
//        l'absence n'est pas un zéro : (48 + 28) / 5 = 15,20
//        (avec un zéro ce serait 76 / 9 = 8,44)
//   SOW Ibrahima   : maths DISPENSÉ, français effacé (vide), anglais 9
//        seul l'anglais compte : 18 / 2 = 9,00
//   KEITA Salif    : aucune note → pas de moyenne, pas de rang
//
//   Classement : Fatou 15,20 (1er), Aminata 14,78 (2e), Mamadou 12,56 (3e),
//   Ibrahima 9,00 (4e), Salif non classé.
//   Classe : 4 évalués, 3 admis (≥ 10), 1 non admis, taux 75,00 %,
//   moyenne (1256 + 1478 + 1520 + 900) / 4 = 1288,5 → 12,89.
//   Par matière : maths (12 ; 15) moyenne 13,50 ; français (15 ; 13 ; 16)
//   moyenne 14,67 ; anglais (10 ; 17 ; 14 ; 9) moyenne 12,50.
// ---------------------------------------------------------------------------

void verifierPdf(DocumentPdf pdf) {
  expect(String.fromCharCodes(pdf.octets.take(5)), '%PDF-');
  final fin = String.fromCharCodes(pdf.octets.sublist(pdf.octets.length - 16));
  expect(fin, contains('%%EOF'));
  expect(pdf.octets.length, greaterThan(3000));
}

double? nombreDe(Cellule c) => c.nombre ?? double.tryParse(c.texte.replaceAll(',', '.'));

bool contientNombre(List<Cellule> ligne, double valeur) =>
    ligne.any((c) => nombreDe(c) != null && (nombreDe(c)! - valeur).abs() < 0.0001);

void main() {
  sqfliteFfiInit();
  late Directory tmp;

  setUp(() => tmp = Directory.systemTemp.createTempSync('gesco_parcours_'));
  tearDown(() {
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  test(
    'parcours complet sur une base vide',
    timeout: const Timeout(Duration(minutes: 4)),
    () async {
      final chemin = p.join(tmp.path, 'gesco.db');
      final sorties = Directory(p.join(tmp.path, 'sorties'))..createSync();
      final police = polices();

      Future<GestionBaseApp> ouvrir() => GestionBaseApp.demarrer(
            fabrique: databaseFactoryFfi,
            chemin: chemin,
            demarrerPlanificateur: false,
          );

      // ------------------------------------------------ 0. base vide, sans compte
      final g = await ouvrir();
      var e = g.etat.value;
      expect(e.acces.charge, isTrue);
      expect(e.acces.aucunCompte, isTrue, reason: 'aucun compte au premier démarrage');
      expect(await e.services.annees.lister(), isEmpty);
      expect((await e.services.etablissements.lire()).nom, isEmpty);
      await e.acces.utiliserSansCompte();
      expect(e.acces.sansCompte, isTrue);
      var s = e.services;

      // ----------------------------------------------------------- 1. établissement
      await s.etablissements.enregistrer(const Etablissement(
        nom: 'Groupe Scolaire Test',
        adresse: 'Tombolia, Conakry',
        telephone: '+224 620 00 00 00',
        directeur: 'Mamadou Diallo',
      ));
      final etab = await s.etablissements.lire();
      expect(etab.nom, 'Groupe Scolaire Test');
      expect(etab.directeur, 'Mamadou Diallo');

      // ------------------------------------------------------------------- 2. année
      final annee = await s.annees.creer('2026-2027', activer: true);
      expect(annee.active, isTrue);
      expect(await s.annees.lister(), hasLength(1));

      // --------------------------------------------- 3. classe, matières, coefficients
      final classe = await s.classes.creer(anneeId: annee.id, nom: '10e A', niveauCode: 10);
      final maths = (await s.matieres.ajouter(classeId: classe.id, nom: 'Mathématiques', coefficient: 400)).id;
      final fr = (await s.matieres.ajouter(classeId: classe.id, nom: 'Français', coefficient: 300)).id;
      final ang = (await s.matieres.ajouter(classeId: classe.id, nom: 'Anglais', coefficient: 200)).id;
      final matieres = await s.matieres.lister(classe.id);
      expect([for (final m in matieres) (m.nom, m.coefficient)], [
        ('Mathématiques', 400),
        ('Français', 300),
        ('Anglais', 200),
      ]);

      // ------------------------------------------------------------------ 4. élèves
      const identites = [
        ('BARRY', 'Mamadou', 'M'),
        ('DIALLO', 'Aminata', 'F'),
        ('CAMARA', 'Fatou', 'F'),
        ('SOW', 'Ibrahima', 'M'),
        ('KEITA', 'Salif', 'M'),
      ];
      final ins = <int>[];
      for (final (i, (nom, prenom, sexe)) in identites.indexed) {
        ins.add(await s.eleves.inscrire(
          Eleve(matricule: '2026-000${i + 1}', nom: nom, prenom: prenom, sexe: sexe),
          anneeId: annee.id,
          classeId: classe.id,
        ));
      }
      final (mamadou, aminata, fatou, ibrahima, salif) = (ins[0], ins[1], ins[2], ins[3], ins[4]);
      final inscrits = await s.eleves.lister(annee.id, classeId: classe.id);
      expect(inscrits, hasLength(5));

      // ------------------------------------------------ 5. fiche de notes imprimable
      final fiches = construireFichesNotes(
        etablissement: etab,
        anneeLibelle: annee.libelle,
        classeNom: classe.nom,
        eleves: inscrits,
        matieres: matieres,
        options: const OptionsFicheNotes(periode: 'Octobre', intitules: ['Devoir', 'Composition']),
      );
      expect(fiches.map((f) => f.matiereNom), ['Mathématiques', 'Français', 'Anglais']);
      for (final f in fiches) {
        expect(f.lignes, hasLength(5), reason: 'les cinq élèves sont sur chaque fiche');
      }
      final pdfFiches = await genererFichesNotesPdf(
        fiches,
        style: StyleBulletin.classiqueBleu,
        polices: police,
      );
      verifierPdf(pdfFiches);
      expect(pdfFiches.pages, 3, reason: 'une page par matière');

      // ------------------------- 6. saisie : note, correction, absent, dispensé, vide
      Future<void> note(int inscription, int matiere, Saisie? saisie) => s.notes.enregistrer(
            inscriptionId: inscription,
            matiereId: matiere,
            mois: 10,
            saisie: saisie,
          );
      await note(mamadou, maths, Saisie.valeur(1200));
      await note(mamadou, fr, Saisie.valeur(1500));
      await note(mamadou, ang, Saisie.valeur(800)); // erreur de frappe...
      await note(mamadou, ang, Saisie.valeur(1000)); // ... corrigée
      await note(aminata, maths, Saisie.valeur(1500));
      await note(aminata, fr, Saisie.valeur(1300));
      await note(aminata, ang, Saisie.valeur(1700));
      await note(fatou, maths, const Saisie.absent());
      await note(fatou, fr, Saisie.valeur(1600));
      await note(fatou, ang, Saisie.valeur(1400));
      await note(ibrahima, maths, const Saisie.dispense());
      await note(ibrahima, fr, Saisie.valeur(500));
      await note(ibrahima, fr, null); // effacée : redevient « non saisie », jamais zéro
      await note(ibrahima, ang, Saisie.valeur(900));
      // Salif : aucune saisie.

      // -------------------------------------------- 7. classement et statistiques
      const octobre = Portee.mois(10);
      var calcul = (await chargerToutesLesClasses(s, annee.id)).single;
      final lignes = lignesClassement(calcul, octobre);
      final parMatricule = {for (final l in lignes) l.eleve.matricule: l};

      void verifierEleve(String matricule, int? moyenne, int? rang, String mention, String decision, bool? incomplet) {
        final l = parMatricule[matricule]!;
        expect(l.moyenne, moyenne, reason: 'moyenne de $matricule');
        expect(l.rang, rang, reason: 'rang de $matricule');
        expect(l.mention, mention, reason: 'mention de $matricule');
        expect(l.decision, decision, reason: 'décision de $matricule');
        if (incomplet != null) expect(l.incomplet, incomplet, reason: 'incomplet : $matricule');
      }

      verifierEleve('2026-0003', 1520, 1, 'Bien', 'Admis(e)', true); // Fatou, absente en maths
      verifierEleve('2026-0002', 1478, 2, 'Bien', 'Admis(e)', false); // Aminata
      verifierEleve('2026-0001', 1256, 3, 'Assez bien', 'Admis(e)', false); // Mamadou
      verifierEleve('2026-0004', 900, 4, '', 'Non admis(e)', true); // Ibrahima
      verifierEleve('2026-0005', null, null, '', '', null); // Salif, rien saisi
      expect(parMatricule['2026-0005']!.classe, isFalse, reason: 'Salif n\'est pas classé');
      expect([for (final l in lignes) l.eleve.matricule].last, '2026-0005',
          reason: 'les non classés sont en fin de liste');

      final stats = calcul.stats(octobre);
      expect(stats.effectif, 5);
      expect((stats.filles, stats.garcons), (2, 3));
      expect(stats.evalues, 4, reason: 'Salif n\'a pas de moyenne : il n\'est pas évalué');
      expect((stats.admis, stats.nonAdmis), (3, 1));
      expect(stats.tauxReussiteCentiemes, 7500);
      expect(stats.moyenneClasse, 1289);
      expect(stats.meilleureMoyenne, 1520);
      expect(stats.plusFaibleMoyenne, 900);

      // ---------------------------------------------------------------- 8. bulletins
      final bulletins = construireBulletins(
        calcul: calcul,
        portee: octobre,
        periodeLibelle: 'Octobre',
        type: TypeBulletin.mensuel,
        etablissement: etab,
        anneeLibelle: annee.libelle,
      );
      expect(bulletins, hasLength(5));
      final bulletin = {for (final b in bulletins) b.matricule: b};

      final bFatou = bulletin['2026-0003']!;
      expect(bFatou.moyenne, 1520);
      expect(bFatou.rang, 1);
      expect(bFatou.effectif, 4, reason: 'quatre élèves classés (Salif n\'a pas de moyenne)');
      expect(bFatou.lignes[0].statut, statutAbsent);
      expect(bFatou.lignes[0].note, isNull, reason: 'l\'absence n\'est pas un zéro');
      expect(bFatou.lignes[1].note, 1600);
      expect(bFatou.moyenneClasse, 1289);
      expect(bFatou.meilleureMoyenne, 1520);
      expect(bFatou.plusFaibleMoyenne, 900);

      final bIbrahima = bulletin['2026-0004']!;
      expect(bIbrahima.moyenne, 900);
      expect(bIbrahima.lignes[0].statut, statutDispense);
      expect(bIbrahima.lignes[1].note, isNull, reason: 'une case vide n\'est pas un zéro');
      expect(bIbrahima.lignes[1].statut, isEmpty);
      expect(bIbrahima.lignes[2].note, 900);

      final bSalif = bulletin['2026-0005']!;
      expect(bSalif.moyenne, isNull);
      expect(bSalif.rang, isNull);
      expect(bSalif.lignes.every((l) => l.note == null), isTrue);

      final bAminata = bulletin['2026-0002']!;
      expect(bAminata.lignes[0].rang, 1, reason: 'Aminata est première en maths (15 contre 12)');
      expect(bAminata.lignes[0].moyenneClasse, 1350);
      expect((bAminata.lignes[0].minClasse, bAminata.lignes[0].maxClasse), (1200, 1500));
      expect(bAminata.lignes[1].moyenneClasse, 1467);
      expect(bAminata.lignes[2].moyenneClasse, 1250);
      expect(bAminata.lignes[2].rang, 1);
      expect(bulletin['2026-0001']!.lignes[2].rang, 3, reason: 'Mamadou 3e en anglais (10)');

      for (final style in [StyleBulletin.modeleGuineeStyle, StyleBulletin.classiqueBleu]) {
        final pdf = await genererBulletinsPdf(bulletins, style: style, polices: police);
        verifierPdf(pdf);
        expect(pdf.pages, 5, reason: 'une page par élève (${style.nom})');
      }

      final classement = construireClassement(
        calcul: calcul,
        portee: octobre,
        periodeLibelle: 'Octobre',
        etablissement: etab,
        anneeLibelle: annee.libelle,
      );
      expect(classement.lignes, hasLength(5));
      final pdfClassement = await genererClassementPdf(
        classement,
        style: StyleBulletin.classiqueBleu,
        polices: police,
      );
      verifierPdf(pdfClassement);
      expect(pdfClassement.pages, 1);

      // ------------------------------------------------------------ 9. exports
      final export = ServiceExport(s);

      // Excel : notes de la classe pour octobre, relu depuis le fichier enregistré.
      final classeur = await export.construire(
        TypeExport.notesParClasse,
        anneeId: annee.id,
        options: OptionsExport(classeId: classe.id, cle: 'm10'),
      );
      final xlsx = await export.enregistrer(classeur, dossier: sorties);
      expect(xlsx.fichier.existsSync(), isTrue);
      final lu = lireClasseur(await xlsx.fichier.readAsBytes());
      final toutesLignes = [for (final f in lu.feuilles) ...f.lignes];
      List<Cellule> ligneDe(String nom) =>
          toutesLignes.firstWhere((l) => l.any((c) => c.texte.contains(nom)), orElse: () => []);
      expect(contientNombre(ligneDe('CAMARA'), 15.2), isTrue, reason: 'Fatou : 15,20 dans l\'Excel');
      expect(contientNombre(ligneDe('DIALLO'), 14.78), isTrue);
      expect(contientNombre(ligneDe('BARRY'), 12.56), isTrue);
      expect(ligneDe('KEITA'), isNotEmpty);
      expect(
        ligneDe('KEITA').any((c) => c.nombre == 0),
        isFalse,
        reason: 'Salif n\'a aucune note : aucun zéro dans l\'Excel',
      );

      // CSV : table des moyennes, relue depuis le fichier enregistré.
      final csv = await export.construireCsv(TypeCsv.moyennes, anneeId: annee.id);
      final csvEnregistre = await export.enregistrerCsv(csv, dossier: sorties);
      final feuille = lireCsv(await csvEnregistre.fichiers.single.readAsBytes());
      final entete = [for (final c in feuille.lignes.first) c.texte];
      final iMatricule = entete.indexOf('matricule');
      final iMoyenne = entete.indexOf('moyenne');
      final iRang = entete.indexOf('rang');
      expect([iMatricule, iMoyenne, iRang], everyElement(greaterThanOrEqualTo(0)));
      final donnees = feuille.lignes.skip(1).toList();
      List<List<Cellule>> deEleve(String matricule) =>
          [for (final l in donnees) if (l[iMatricule].texte == matricule) l];
      expect(
        deEleve('2026-0003').any((l) => nombreDe(l[iMoyenne]) == 15.2 && nombreDe(l[iRang]) == 1),
        isTrue,
        reason: 'Fatou : moyenne 15,20 et rang 1 dans le CSV',
      );
      expect(
        deEleve('2026-0005').every((l) => l[iMoyenne].texte.isEmpty && l[iRang].texte.isEmpty),
        isTrue,
        reason: 'Salif : moyenne et rang vides dans le CSV, jamais 0',
      );

      // CSV « année complète » : un dossier avec toutes les tables.
      final complet = await export.construireCsv(TypeCsv.anneeComplete, anneeId: annee.id);
      final completEnregistre = await export.enregistrerCsv(complet, dossier: sorties);
      expect(completEnregistre.dossier, isNotNull);
      expect(completEnregistre.lignesParTable['eleves'], 5);
      expect(completEnregistre.lignesParTable['classes'], 1);
      expect(completEnregistre.lignesParTable['matieres'], 3);

      // --------------------------------------------------- 10. sauvegarde manuelle
      final sauvegarde = await e.sauvegarde!.creerManuelle();
      expect(File(sauvegarde.sauvegarde.chemin).existsSync(), isTrue);

      // Après la sauvegarde, on modifie : un sixième élève et une note de Mamadou.
      await s.eleves.inscrire(
        const Eleve(matricule: '2026-0006', nom: 'BAH', prenom: 'Kadiatou', sexe: 'F'),
        anneeId: annee.id,
        classeId: classe.id,
      );
      await note(mamadou, maths, Saisie.valeur(2000));
      expect(await s.eleves.lister(annee.id, classeId: classe.id), hasLength(6));

      // ------------------------------------------------------ 11. fermer et rouvrir
      await g.fermer();
      final g2 = await ouvrir();
      addTearDown(g2.fermer);
      e = g2.etat.value;
      s = e.services;
      expect(e.acces.sansCompte, isTrue, reason: 'GESCO se rouvre sans demander de compte');
      expect(await s.eleves.lister(annee.id, classeId: classe.id), hasLength(6),
          reason: 'les données écrites sont toujours là après la réouverture');
      calcul = (await chargerToutesLesClasses(s, annee.id)).single;
      expect(
        lignesClassement(calcul, octobre).firstWhere((l) => l.eleve.matricule == '2026-0001').moyenne,
        1611,
        reason: 'Mamadou avec 20 en maths : (80 + 45 + 20) / 9 = 145 / 9 = 16,11',
      );

      // ------------------------------------------------------- 12. restauration
      final restauration = await g2.restaurer(sauvegarde.sauvegarde.chemin);
      expect(restauration.reussie, isTrue, reason: restauration.message);
      expect(restauration.securite, isNotNull, reason: 'une copie de sécurité précède la restauration');
      await g2.redemarrer();
      e = g2.etat.value;
      s = e.services;
      expect(e.acces.sansCompte, isTrue);
      expect(await s.eleves.lister(annee.id, classeId: classe.id), hasLength(5),
          reason: 'le sixième élève, ajouté après la sauvegarde, a disparu');
      calcul = (await chargerToutesLesClasses(s, annee.id)).single;
      final apres = {for (final l in lignesClassement(calcul, octobre)) l.eleve.matricule: l};
      expect(apres['2026-0001']!.moyenne, 1256, reason: 'la note de Mamadou est revenue à 12 en maths');
      expect(apres['2026-0003']!.moyenne, 1520);
      expect(apres['2026-0005']!.moyenne, isNull);

      // --------------------------------------------------- 13. nouvelle année
      final suivante = await s.annees.creer('2027-2028', copierDepuisAnneeId: annee.id, activer: true);
      expect(suivante.active, isTrue);
      expect((await s.annees.obtenir(annee.id))!.active, isFalse);
      final classes2 = await s.classes.lister(suivante.id);
      expect(classes2.map((c) => c.classe.nom), ['10e A'], reason: 'les classes sont reprises');
      final matieres2 = await s.matieres.lister(classes2.single.classe.id);
      expect([for (final m in matieres2) (m.nom, m.coefficient)], [
        ('Mathématiques', 400),
        ('Français', 300),
        ('Anglais', 200),
      ], reason: 'les matières et leurs coefficients sont repris');
      expect(await s.eleves.lister(suivante.id), isEmpty, reason: 'aucun élève n\'est repris tout seul');

      // Réinscription d'une élève de l'année précédente : sans aucune note reprise.
      final eleveAminata = inscrits.firstWhere((x) => x.inscriptionId == aminata).eleveId;
      await s.eleves.inscrireExistant(
        eleveId: eleveAminata,
        anneeId: suivante.id,
        classeId: classes2.single.classe.id,
      );
      final calcul2 = (await chargerToutesLesClasses(s, suivante.id)).single;
      expect(calcul2.eleves, hasLength(1));
      expect(
        lignesClassement(calcul2, octobre).single.moyenne,
        isNull,
        reason: 'les notes de 2026-2027 ne sont pas reprises dans 2027-2028',
      );

      // L'année passée est intacte.
      final ancien = (await chargerToutesLesClasses(s, annee.id)).single;
      expect(ancien.eleves, hasLength(5));
      expect(
        lignesClassement(ancien, octobre).firstWhere((l) => l.eleve.matricule == '2026-0002').moyenne,
        1478,
      );
    },
  );
}
