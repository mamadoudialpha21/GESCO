import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gesco/app/services.dart';
import 'package:gesco/app/session.dart';
import 'package:gesco/data/erreurs.dart';
import 'package:gesco/data/gesco_database.dart';
import 'package:gesco/data/modeles_donnees.dart';
import 'package:gesco/data/modeles_securite.dart';
import 'package:gesco/domain/modeles.dart' show Saisie;
import 'package:gesco/domain/permissions.dart';
import 'package:gesco/import_export/export_base_externe.dart';
import 'package:gesco/import_export/export_csv.dart';
import 'package:gesco/import_export/import_eleves.dart';
import 'package:gesco/import_export/lecture_tableur.dart';
import 'package:gesco/import_export/service_export.dart';
import 'package:gesco/import_export/service_import_eleves.dart';
import 'package:gesco/tableur/classeur.dart';
import 'package:gesco/tableur/csv.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Matcher erreurContenant(String texte) => throwsA(
      isA<ErreurGesco>().having((e) => e.message, 'message', contains(texte)),
    );

String nomDe(FileSystemEntity f) => f.path.split(Platform.pathSeparator).last;

Uint8List octetsUtf8(String texte) => Uint8List.fromList(utf8.encode(texte));

/// Export CSV : un fichier par table, mêmes colonnes que l'échange avec une autre
/// base de données, et relecture de l'export des élèves par l'import.
///
/// Jeu de données (celui de `export_echange_test.dart`) : collège 7e A (BARRY,
/// DIALLO, SOW parti) et primaire CE1 B (CAMARA). Moyennes de novembre, à la main :
///   BARRY  : (16 × 2 + 14 × 1) / 3 = 46 / 3 = 15,33  (rang 1)
///   DIALLO : 8 × 2 / 2 = 8,00 (le français est absent, donc exclu)  (rang 2)
void main() {
  sqfliteFfiInit();

  late GescoDatabase gdb;
  late Services s;
  late ServiceExport service;
  late Directory dossier;
  late int annee;
  late int classeCollege, classePrimaire;
  late int maths, francais, calcul;
  late int barry, diallo, sow, camara;

  final instant = DateTime(2026, 11, 22, 10, 30, 15);

  Future<void> peupler(Services s, int anneeId) async {
    classeCollege = (await s.classes.creer(anneeId: anneeId, nom: '7e A', niveauCode: 7)).id;
    classePrimaire = (await s.classes.creer(anneeId: anneeId, nom: 'CE1 B', niveauCode: 3)).id;
    maths = (await s.matieres.ajouter(classeId: classeCollege, nom: 'Maths', coefficient: 200)).id;
    francais =
        (await s.matieres.ajouter(classeId: classeCollege, nom: 'Français', coefficient: 100)).id;
    calcul = (await s.matieres.ajouter(classeId: classePrimaire, nom: 'Calcul', coefficient: 100)).id;
    Future<int> inscrire(String matricule, String nom, String prenom, String sexe, int classe) =>
        s.eleves.inscrire(
          Eleve(
            matricule: matricule,
            nom: nom,
            prenom: prenom,
            sexe: sexe,
            dateNaissance: '2011-03-05',
            lieuNaissance: 'Conakry',
            nomPere: 'Père $nom',
            contactParent: '620000000',
          ),
          anneeId: anneeId,
          classeId: classe,
        );
    barry = await inscrire('2026-0001', 'BARRY', 'Mamadou', 'M', classeCollege);
    diallo = await inscrire('2026-0002', 'DIALLO', 'Aminata', 'F', classeCollege);
    sow = await inscrire('2026-0003', 'SOW', 'Ibrahima', 'M', classeCollege);
    camara = await inscrire('2026-0004', 'CAMARA', 'Fatou', 'F', classePrimaire);
    await s.eleves.enregistrerSortie(sow, StatutInscription.depart, motif: 'Déménagement');
  }

  setUp(() async {
    gdb = await GescoDatabase.ouvrir(
      fabrique: databaseFactoryFfi,
      chemin: inMemoryDatabasePath,
    );
    s = Services(gdb, session: Session.sansControle(), iterations: 2);
    service = ServiceExport(s, maintenant: () => instant);
    dossier = Directory.systemTemp.createTempSync('gesco_csv_');
    await s.etablissements.enregistrer(const Etablissement(
      nom: 'Groupe Scolaire Test',
      adresse: 'Conakry',
      directeur: 'M. Camara',
    ));
    annee = (await s.annees.creer('2026-2027', activer: true)).id;
    await peupler(s, annee);

    Future<void> note(int ins, int matiere, int mois, Saisie saisie) => s.notes.enregistrer(
          inscriptionId: ins,
          matiereId: matiere,
          mois: mois,
          saisie: saisie,
        );
    await note(barry, maths, 11, const Saisie.valeur(1600));
    await note(barry, francais, 11, const Saisie.valeur(1400));
    await note(barry, maths, 1, const Saisie.valeur(1800));
    await note(diallo, maths, 11, const Saisie.valeur(800));
    await note(diallo, francais, 11, const Saisie.absent());
    await note(camara, calcul, 12, const Saisie.valeur(1500));
  });

  tearDown(() async {
    await gdb.fermer();
    if (dossier.existsSync()) dossier.deleteSync(recursive: true);
  });

  Future<FichiersCsv> csv(TypeCsv t) => service.construireCsv(t, anneeId: annee);

  Future<PaquetEchange> echange({bool matieres = true}) async =>
      (await service.construireEchange(anneeId: annee, avecMoyennesMatieres: matieres)).paquet;

  FeuilleLue lire(FichierCsv f) => lireCsv(f.octets);

  int colonne(FeuilleLue f, String nom) {
    final i = [for (final c in f.lignes.first) c.texte].indexOf(nom);
    expect(i, greaterThanOrEqualTo(0), reason: 'colonne $nom');
    return i;
  }

  String valeur(FeuilleLue f, int ligne, String nom) => f.cellule(ligne, colonne(f, nom)).texte;

  /// Indices des lignes de données dont les colonnes ont ces valeurs.
  List<int> lignesOu(FeuilleLue f, Map<String, String> criteres) => [
        for (var i = 1; i < f.nbLignes; i++)
          if (criteres.entries.every((c) => valeur(f, i, c.key) == c.value)) i,
      ];

  int uneLigne(FeuilleLue f, Map<String, String> criteres) {
    final l = lignesOu(f, criteres);
    expect(l, hasLength(1), reason: '$criteres');
    return l.single;
  }

  group('un fichier par type', () {
    test('noms et colonnes : exactement celles de la table d\'échange du même nom', () async {
      final p = await echange();
      const attendus = {
        TypeCsv.eleves: 'eleves',
        TypeCsv.classes: 'classes',
        TypeCsv.matieres: 'matieres',
        TypeCsv.notes: 'notes',
        TypeCsv.moyennes: 'moyennes',
        TypeCsv.classements: 'classements',
        TypeCsv.resultatsAnnuels: 'resultats_annuels',
      };
      for (final e in attendus.entries) {
        final f = await csv(e.key);
        expect(f.fichiers, hasLength(1), reason: e.key.libelle);
        expect(f.lisezMoi, isNull, reason: 'un seul fichier : pas de LISEZ-MOI');
        final fichier = f.fichiers.single;
        expect(fichier.nom, '${e.value}.csv');
        // « classements » et « resultats_annuels » reprennent les colonnes de « moyennes ».
        final source = p.table(e.value == 'classements' || e.value == 'resultats_annuels'
            ? 'moyennes'
            : e.value);
        expect(fichier.colonnes, [for (final c in source.colonnes) c.nom], reason: e.key.libelle);
        expect(lire(fichier).lignes.first.length, source.colonnes.length);
      }
    });

    test('l\'année complète : une table par fichier, les neuf de l\'échange', () async {
      final p = await echange();
      final f = await csv(TypeCsv.anneeComplete);
      expect([for (final x in f.fichiers) x.nom], [for (final t in p.tables) '${t.nom}.csv']);
      expect(f.fichiers, hasLength(9));
      expect(f.lisezMoi, isNotNull);
      expect(f.nbLignes, p.lignesParTable.values.reduce((a, b) => a + b));
      for (final x in f.fichiers) {
        final t = p.table(x.table.nom);
        expect(x.colonnes, [for (final c in t.colonnes) c.nom]);
        expect(x.nbLignes, t.nbLignes, reason: t.nom);
      }
    });

    test('chaque fichier commence par la marque UTF-8 et se relit avec ses lignes', () async {
      for (final t in TypeCsv.values) {
        final f = await csv(t);
        for (final x in f.fichiers) {
          expect(x.octets.sublist(0, 3), bomUtf8, reason: '${t.libelle} ${x.nom}');
          final lu = lire(x);
          expect(lu.nbLignes, x.nbLignes + 1, reason: '${t.libelle} ${x.nom}');
        }
      }
    });
  });

  group('contenu', () {
    test('chaque ligne de chaque table se retrouve cellule par cellule', () async {
      final p = await echange();
      for (final nom in ['eleves', 'classes', 'matieres', 'notes', 'moyennes']) {
        final f = await csv(TypeCsv.values.firstWhere((t) => t.table == nom));
        final table = p.table(nom);
        final lu = lire(f.fichiers.single);
        expect(lu.nbLignes, table.nbLignes + 1, reason: nom);
        for (var i = 0; i < table.nbLignes; i++) {
          for (var j = 0; j < table.colonnes.length; j++) {
            expect(lu.cellule(i + 1, j).texte, texteChampCsv(table.lignes[i][j]).trim(),
                reason: '$nom ligne ${i + 1} colonne ${table.colonnes[j].nom}');
          }
        }
      }
    });

    test('élèves : fiche complète avec accents, matricule en texte, partis inclus', () async {
      final f = lire((await csv(TypeCsv.eleves)).fichiers.single);
      expect(f.nbLignes, 5, reason: '4 élèves et la ligne des colonnes');
      final b = uneLigne(f, {'matricule': '2026-0001'});
      expect(valeur(f, b, 'nom'), 'BARRY');
      expect(valeur(f, b, 'prenom'), 'Mamadou');
      expect(valeur(f, b, 'sexe'), 'M');
      expect(valeur(f, b, 'date_naissance'), '2011-03-05');
      expect(valeur(f, b, 'lieu_naissance'), 'Conakry');
      expect(valeur(f, b, 'nom_pere'), 'Père BARRY');
      expect(valeur(f, b, 'contact_parent'), '620000000');
      expect(valeur(f, b, 'classe'), '7e A');
      expect(valeur(f, b, 'statut'), 'inscrit');
      expect(valeur(f, uneLigne(f, {'matricule': '2026-0003'}), 'statut'), 'depart');
      expect(valeur(f, uneLigne(f, {'matricule': '2026-0004'}), 'classe'), 'CE1 B');
    });

    test('classes et matières : coefficients avec une virgule décimale', () async {
      final classes = lire((await csv(TypeCsv.classes)).fichiers.single);
      final c = uneLigne(classes, {'nom': '7e A'});
      expect(valeur(classes, c, 'cycle'), 'college');
      expect(valeur(classes, c, 'effectif_inscrits'), '2');
      expect(valeur(classes, c, 'effectif_total'), '3');

      final matieres = lire((await csv(TypeCsv.matieres)).fichiers.single);
      expect(matieres.nbLignes, 4, reason: '3 matières et la ligne des colonnes');
      final m = uneLigne(matieres, {'nom': 'Maths'});
      expect(valeur(matieres, m, 'coefficient'), '2,00');
      expect(valeur(matieres, m, 'bareme'), '20');
      expect(valeur(matieres, m, 'classe'), '7e A');
      expect(valeur(matieres, uneLigne(matieres, {'nom': 'Français'}), 'coefficient'), '1,00');
    });

    test('notes : la note avec une virgule, l\'absent sans note (jamais zéro)', () async {
      final f = lire((await csv(TypeCsv.notes)).fichiers.single);
      expect(f.nbLignes, 7, reason: '6 notes et la ligne des colonnes');
      // BARRY en novembre : Maths 16 et Français 14.
      final barryNovembre = lignesOu(f, {'matricule': '2026-0001', 'libelle_mois': 'Novembre'});
      expect([for (final i in barryNovembre) valeur(f, i, 'note_sur_20')].toSet(), {'16,00', '14,00'});
      expect(barryNovembre, hasLength(2));
      expect(valeur(f, barryNovembre.first, 'etat'), 'saisie');
      final absent = lignesOu(f, {'matricule': '2026-0002', 'etat': 'absent'});
      expect(absent, hasLength(1));
      expect(valeur(f, absent.single, 'note_sur_20'), '');
      expect(f.cellule(absent.single, colonne(f, 'note_sur_20')).vide, isTrue);
      expect(f.cellule(absent.single, colonne(f, 'note_sur_20')).nombre, isNull);
    });

    test('moyennes : valeurs calculées à la main, élève parti sans moyenne ni rang', () async {
      final f = lire((await csv(TypeCsv.moyennes)).fichiers.single);
      final b = uneLigne(f, {'matricule': '2026-0001', 'etendue': 'm11'});
      expect(valeur(f, b, 'moyenne'), '15,33');
      expect(valeur(f, b, 'rang'), '1');
      final d = uneLigne(f, {'matricule': '2026-0002', 'etendue': 'm11'});
      expect(valeur(f, d, 'moyenne'), '8,00');
      expect(valeur(f, d, 'rang'), '2');
      final parti = uneLigne(f, {'matricule': '2026-0003', 'etendue': 'm11'});
      expect(valeur(f, parti, 'moyenne'), '');
      expect(valeur(f, parti, 'rang'), '');
      expect(valeur(f, parti, 'statut'), 'depart');
    });

    test('classements : seulement les élèves classés, par classe, période puis rang', () async {
      final p = await echange(matieres: false);
      final moyennes = p.table('moyennes');
      final iRang = moyennes.colonnes.indexWhere((c) => c.nom == 'rang');
      final nbClasses = moyennes.lignes.where((l) => l[iRang] != null).length;
      final f = lire((await csv(TypeCsv.classements)).fichiers.single);
      expect(f.nbLignes - 1, nbClasses);
      expect(nbClasses, greaterThan(0));
      expect(nbClasses, lessThan(moyennes.nbLignes), reason: 'les non classés sont écartés');
      expect(lignesOu(f, {'matricule': '2026-0003'}), isEmpty, reason: 'SOW est parti : sans rang');
      for (var i = 1; i < f.nbLignes; i++) {
        expect(valeur(f, i, 'rang'), isNotEmpty);
      }
      // Novembre en 7e A : BARRY (rang 1) avant DIALLO (rang 2).
      final b = uneLigne(f, {'matricule': '2026-0001', 'etendue': 'm11'});
      final d = uneLigne(f, {'matricule': '2026-0002', 'etendue': 'm11'});
      expect(b, lessThan(d));
      expect(valeur(f, b, 'moyenne'), '15,33');
      // Dans chaque classe et chaque étendue, les rangs ne décroissent jamais, et les
      // étendues d'une classe se suivent (jamais mélangées).
      final vues = <String>{};
      String? precedent;
      var rangPrecedent = 0;
      for (var i = 1; i < f.nbLignes; i++) {
        final groupe = '${valeur(f, i, 'classe_id')}|${valeur(f, i, 'etendue')}';
        final rang = int.parse(valeur(f, i, 'rang'));
        if (groupe != precedent) {
          expect(vues.add(groupe), isTrue, reason: 'groupe $groupe déjà vu : lignes mélangées');
          precedent = groupe;
        } else {
          expect(rang, greaterThanOrEqualTo(rangPrecedent), reason: 'ligne ${i + 1}');
        }
        rangPrecedent = rang;
      }
    });

    test('résultats annuels : une ligne par élève, étendue « annee », classes puis rangs', () async {
      final f = lire((await csv(TypeCsv.resultatsAnnuels)).fichiers.single);
      expect(f.nbLignes, 5, reason: '4 élèves et la ligne des colonnes');
      for (var i = 1; i < f.nbLignes; i++) {
        expect(valeur(f, i, 'etendue'), 'annee');
      }
      final matricules = [for (var i = 1; i < f.nbLignes; i++) valeur(f, i, 'matricule')];
      expect(matricules.toSet(), {'2026-0001', '2026-0002', '2026-0003', '2026-0004'});
      // Classe du collège d'abord, CAMARA (primaire) à la fin ; SOW, sans rang, clôt la 7e A.
      expect(matricules.last, '2026-0004');
      expect(matricules[2], '2026-0003');
      expect(valeur(f, 3, 'rang'), '');
      expect(valeur(f, 3, 'moyenne'), '', reason: 'aucune note : pas de moyenne, jamais zéro');
      expect(valeur(f, 3, 'statut'), 'depart');
    });
  });

  group('enregistrement', () {
    test('un seul fichier : relu, nommé avec l\'année et l\'heure, jamais écrasé', () async {
      final f = await csv(TypeCsv.eleves);
      final e = await service.enregistrerCsv(f, dossier: dossier);
      expect(e.dossier, isNull);
      expect(e.fichiers, hasLength(1));
      expect(nomDe(e.fichiers.single), 'Eleves_2026-2027_20261122-103015.csv');
      expect(e.lignesParTable, {'eleves': 4});
      expect(e.nbLignes, 4);
      final lus = await e.fichiers.single.readAsBytes();
      expect(lus, f.fichiers.single.octets);
      expect(lus.sublist(0, 3), bomUtf8);
      expect(lireCsv(lus).nbLignes, 5);

      final copie = await service.enregistrerCsv(f, dossier: dossier);
      expect(nomDe(copie.fichiers.single), 'Eleves_2026-2027_20261122-103015_2.csv');
      expect(dossier.listSync().map(nomDe).toList()..sort(), [
        'Eleves_2026-2027_20261122-103015.csv',
        'Eleves_2026-2027_20261122-103015_2.csv',
      ], reason: 'aucun fichier temporaire ne reste');
    });

    test('plusieurs fichiers : un nouveau dossier avec LISEZ-MOI.txt, jamais écrasé', () async {
      final p = await echange();
      final f = await csv(TypeCsv.anneeComplete);
      final e = await service.enregistrerCsv(f, dossier: dossier);
      expect(e.dossier, isNotNull);
      expect(nomDe(e.dossier!), 'Export_CSV_annee_complete_2026-2027_20261122-103015');
      expect(e.fichiers, hasLength(9));
      expect(e.lignesParTable, p.lignesParTable);
      expect(e.nbLignes, f.nbLignes);
      expect(e.dossier!.listSync().map(nomDe).toList()..sort(), [
        for (final t in p.tables) '${t.nom}.csv',
        'LISEZ-MOI.txt',
      ]..sort());
      for (final fichier in e.fichiers) {
        expect((await fichier.readAsBytes()).sublist(0, 3), bomUtf8);
      }
      // Les notes d'une table vide ne sont pas oubliées : le fichier existe, avec ses colonnes.
      expect(e.fichiers.map(nomDe), contains('moyennes_matieres.csv'));

      final deuxieme = await service.enregistrerCsv(f, dossier: dossier);
      expect(nomDe(deuxieme.dossier!), 'Export_CSV_annee_complete_2026-2027_20261122-103015_2');
      expect(dossier.listSync().whereType<Directory>(), hasLength(2));
    });

    test('LISEZ-MOI : établissement, année, format et chaque fichier avec ses colonnes', () async {
      final p = await echange();
      final e = await service.enregistrerCsv(await csv(TypeCsv.anneeComplete), dossier: dossier);
      final octets = await File('${e.dossier!.path}${Platform.pathSeparator}LISEZ-MOI.txt').readAsBytes();
      expect(octets.sublist(0, 3), bomUtf8);
      final texte = utf8.decode(octets.sublist(3));
      expect(texte, contains('Groupe Scolaire Test'));
      expect(texte, contains('2026-2027'));
      expect(texte, contains(identifiantFormatEchange));
      expect(texte, contains('UTF-8'));
      expect(texte, contains('point-virgule'));
      expect(texte, contains('virgule'));
      for (final t in p.tables) {
        expect(texte, contains('${t.nom}.csv'));
        for (final c in t.colonnes) {
          expect(texte, contains(c.nom), reason: '${t.nom}.${c.nom}');
        }
      }
      expect(texte, contains('matricule'));
    });

    test('année complète sans note : les tables vides sont écrites avec leurs colonnes', () async {
      final vide = await GescoDatabase.ouvrir(
        fabrique: databaseFactoryFfi,
        chemin: inMemoryDatabasePath,
      );
      addTearDown(vide.fermer);
      final sv = Services(vide, session: Session.sansControle(), iterations: 2);
      final a = (await sv.annees.creer('2026-2027', activer: true)).id;
      await peupler(sv, a);
      final svc = ServiceExport(sv, maintenant: () => instant);
      final f = await svc.construireCsv(TypeCsv.anneeComplete, anneeId: a);
      final notes = f.fichiers.firstWhere((x) => x.nom == 'notes.csv');
      expect(notes.nbLignes, 0);
      final e = await svc.enregistrerCsv(f, dossier: dossier);
      final fichierNotes = e.fichiers.firstWhere((x) => nomDe(x) == 'notes.csv');
      final lu = lireCsv(await fichierNotes.readAsBytes());
      expect(lu.nbLignes, 1, reason: 'les noms des colonnes seulement');
      expect(lu.lignes.first.length, notes.colonnes.length);
    });

    test('journal : l\'export est noté', () async {
      await csv(TypeCsv.eleves);
      final lignes = await gdb.db.query('journal', where: "action = 'export' AND entite = 'csv'");
      expect(lignes, hasLength(1));
      expect(lignes.single['details'], contains('Élèves'));
      expect(lignes.single['details'], contains('1 fichier'));
      expect(lignes.single['details'], contains('4 lignes'));
    });

    test('un fichier qui ne se relit pas comme prévu : erreur, et rien n\'est laissé', () async {
      const table = TableEchange(
        nom: 'essai',
        description: 'Table d\'essai.',
        colonnes: [ColonneEchange('a', 'Colonne a.')],
        lignes: [],
      );
      FichierCsv fichier(String nom, int nbLignes) => FichierCsv(
            nom: nom,
            table: table,
            colonnes: const ['a'],
            nbLignes: nbLignes,
            octets: octetsCsv(['a'], [
              ['x'],
            ]),
          );

      // Un fichier seul annoncé avec 5 lignes alors qu'il n'en contient qu'une.
      final seul = FichiersCsv(type: TypeCsv.eleves, nomBase: 'Essai', fichiers: [fichier('a.csv', 5)]);
      await expectLater(service.enregistrerCsv(seul, dossier: dossier), erreurContenant('incomplet'));
      expect(dossier.listSync(), isEmpty);

      // Plusieurs fichiers dont le second est faux : le dossier créé disparaît entièrement.
      final plusieurs = FichiersCsv(
        type: TypeCsv.anneeComplete,
        nomBase: 'Essai',
        fichiers: [fichier('a.csv', 1), fichier('b.csv', 3)],
      );
      await expectLater(
          service.enregistrerCsv(plusieurs, dossier: dossier), erreurContenant('incomplet'));
      expect(dossier.listSync(), isEmpty);
    });
  });

  group('refus', () {
    test('une table sans ligne : rien à exporter', () async {
      final vide = await GescoDatabase.ouvrir(
        fabrique: databaseFactoryFfi,
        chemin: inMemoryDatabasePath,
      );
      addTearDown(vide.fermer);
      final sv = Services(vide, session: Session.sansControle(), iterations: 2);
      final a = (await sv.annees.creer('2026-2027', activer: true)).id;
      await peupler(sv, a);
      final svc = ServiceExport(sv);
      await expectLater(svc.construireCsv(TypeCsv.notes, anneeId: a), erreurContenant('Rien à exporter'));
      expect((await svc.construireCsv(TypeCsv.eleves, anneeId: a)).nbLignes, 4);
    });

    test('sans élève inscrit : message clair', () async {
      final vide = await GescoDatabase.ouvrir(
        fabrique: databaseFactoryFfi,
        chemin: inMemoryDatabasePath,
      );
      addTearDown(vide.fermer);
      final sv = Services(vide, session: Session.sansControle(), iterations: 2);
      final a = (await sv.annees.creer('2026-2027', activer: true)).id;
      await sv.classes.creer(anneeId: a, nom: '7e A', niveauCode: 7);
      expect(() => ServiceExport(sv).construireCsv(TypeCsv.eleves, anneeId: a),
          erreurContenant('Aucun élève'));
    });

    test('sans le droit d\'exporter : refusé', () async {
      final session = Session()
        ..ouvrir(const Utilisateur(
          id: 1,
          identifiant: 'lecteur',
          nomComplet: 'Lecteur',
          role: RoleUtilisateur.consultation,
          actif: true,
          creeLe: '2026-01-01',
          permissionsPersonnalisees: {Permission.tableauDeBord, Permission.elevesVoir},
        ));
      final restreint = ServiceExport(Services(gdb, session: session, iterations: 2));
      expect(() => restreint.construireCsv(TypeCsv.eleves, anneeId: annee),
          erreurContenant('autorisation'));
    });

    test('année inconnue : message clair', () async {
      expect(() => service.construireCsv(TypeCsv.eleves, anneeId: 9999), erreurContenant('introuvable'));
    });
  });

  group('import des élèves depuis un CSV', () {
    late GescoDatabase gdbB;
    late Services sB;
    late ServiceImportEleves importB;
    late int anneeB;

    setUp(() async {
      gdbB = await GescoDatabase.ouvrir(
        fabrique: databaseFactoryFfi,
        chemin: inMemoryDatabasePath,
      );
      sB = Services(gdbB, session: Session.sansControle(), iterations: 2);
      anneeB = (await sB.annees.creer('2026-2027', activer: true)).id;
      await sB.classes.creer(anneeId: anneeB, nom: '7e A', niveauCode: 7);
      await sB.classes.creer(anneeId: anneeB, nom: 'CE1 B', niveauCode: 3);
      importB = ServiceImportEleves(sB, maintenant: () => instant);
    });

    tearDown(() async => gdbB.fermer());

    Future<RapportImportEleves> analyser(Uint8List octets) async {
      final classeur = importB.ouvrir(octets);
      final feuille = classeur.feuilles.single;
      final table = lireTable(feuille, indexEntete: importB.feuilles(classeur).single.indexEntete ?? 0);
      return analyserImportEleves(
        table: table,
        association: associerColonnes(table.entetes),
        ctx: await importB.contexte(anneeB),
      );
    }

    test('eleves.csv exporté par GESCO s\'importe tel quel, puis une seconde fois : rien de neuf',
        () async {
      final octets = (await csv(TypeCsv.eleves)).fichiers.single.octets;

      final rapport = await analyser(octets);
      expect(rapport.bloque, isFalse, reason: '${rapport.problemesFichier}');
      expect(rapport.nbErreurs, 0, reason: '${[for (final l in rapport.lignes) l.erreurs]}');
      expect(rapport.nbAImporter, 4);
      expect(rapport.nbDejaPresents, 0);

      final resultat = await importB.importer(
        rapport,
        anneeId: anneeB,
        nomFichier: 'eleves.csv',
        ignorerErreurs: false,
      );
      expect(resultat.nbImportes, 4);
      expect(resultat.nbVerifies, 4);

      final fiches = await sB.eleves.fichesInscrits(anneeB);
      expect(fiches, hasLength(4));
      final parMatricule = {for (final (e, i) in fiches) e.matricule: (e, i)};
      final (barryB, inscBarry) = parMatricule['2026-0001']!;
      expect(barryB.nom, 'BARRY');
      expect(barryB.prenom, 'Mamadou');
      expect(barryB.sexe, 'M');
      expect(barryB.dateNaissance, '2011-03-05');
      expect(barryB.lieuNaissance, 'Conakry');
      expect(barryB.nomPere, 'Père BARRY');
      expect(barryB.contactParent, '620000000');
      expect(inscBarry.classeNom, '7e A');
      expect(parMatricule['2026-0004']!.$2.classeNom, 'CE1 B');

      // Le même fichier une seconde fois : tout est reconnu, rien n'est créé.
      final encore = await analyser(octets);
      expect(encore.nbDejaPresents, 4);
      expect(encore.nbAImporter, 0);
      expect(encore.nbErreurs, 0);
      await expectLater(
        importB.importer(encore, anneeId: anneeB, nomFichier: 'eleves.csv', ignorerErreurs: false),
        erreurContenant('Aucun élève à importer'),
      );
      expect(await sB.eleves.fichesInscrits(anneeB), hasLength(4));
    });

    test('le même matricule deux fois dans le fichier : doublon signalé, rien d\'écrasé', () async {
      final rapport = await analyser(octetsUtf8(
        'matricule;nom;prenom;sexe;classe\r\n'
        '2026-0001;BARRY;Mamadou;M;7e A\r\n'
        '2026-0001;DIALLO;Aminata;F;7e A\r\n',
      ));
      expect(rapport.nbAImporter, 1);
      expect(rapport.nbErreurs, 1);
      expect(rapport.lignes[0].erreurs, isEmpty);
      expect(rapport.lignes[1].erreurs.single, contains('Doublon dans le fichier'));
      expect(rapport.lignes[1].erreurs.single, contains('2026-0001'));
    });

    test('un matricule déjà donné à une autre personne dans GESCO : refusé', () async {
      await sB.eleves.inscrire(
        const Eleve(matricule: '2026-0001', nom: 'SOW', prenom: 'Ibrahima', sexe: 'M'),
        anneeId: anneeB,
        classeId: (await sB.classes.lister(anneeB)).first.classe.id,
      );
      final rapport = await analyser(octetsUtf8(
        'matricule;nom;prenom;sexe;classe\r\n2026-0001;BARRY;Mamadou;M;7e A\r\n',
      ));
      expect(rapport.nbAImporter, 0);
      expect(rapport.lignes.single.erreurs.single, contains('appartient déjà à SOW'));
    });

    test('CSV d\'Excel en français : Windows-1252, « ; », dates JJ/MM/AAAA, zéros du matricule',
        () async {
      final texte = 'Matricule;Nom;Prénom;Sexe;Date de naissance;Classe\r\n'
          '0042;DIALLO;Aïssatou;F;05/03/2011;CE1 B\r\n'
          '0043;BAH;Élodie;F;;7e A\r\n';
      final octets = Uint8List.fromList(latin1.encode(texte));
      // Les accents sont bien codés sur un octet (pas en UTF-8).
      expect(octets, contains(0xEF));
      final rapport = await analyser(octets);
      expect(rapport.nbErreurs, 0, reason: '${[for (final l in rapport.lignes) l.erreurs]}');
      expect(rapport.nbAImporter, 2);
      final a = rapport.lignes[0].eleve!;
      expect(a.matricule, '0042', reason: 'zéros en tête conservés');
      expect(a.prenom, 'Aïssatou');
      expect(a.dateNaissance, '2011-03-05');
      expect(rapport.lignes[1].eleve!.prenom, 'Élodie');
      expect(rapport.lignes[1].eleve!.dateNaissance, isNull);
    });

    test('CSV séparé par des virgules, en UTF-8 sans BOM', () async {
      final rapport = await analyser(octetsUtf8(
        'Matricule,Nom,Prénom,Sexe,Date de naissance,Classe\n'
        '2026-0101,"DIALLO, fils",Mamadou,M,2011-03-05,7e A\n',
      ));
      expect(rapport.nbErreurs, 0, reason: '${[for (final l in rapport.lignes) l.erreurs]}');
      final e = rapport.lignes.single.eleve!;
      expect(e.nom, 'DIALLO, fils');
      expect(e.dateNaissance, '2011-03-05');
    });

    test('un fichier qui n\'est ni un classeur ni un CSV : message clair, rien d\'importé', () async {
      expect(() => importB.ouvrir(Uint8List.fromList([1, 2, 3, 4])),
          erreurContenant('n\'est pas un classeur Excel'));
      expect(await sB.eleves.fichesInscrits(anneeB), isEmpty);
    });
  });
}
