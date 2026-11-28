import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gesco/app/calcul_classe.dart';
import 'package:gesco/app/services.dart';
import 'package:gesco/app/session.dart';
import 'package:gesco/data/erreurs.dart';
import 'package:gesco/data/gesco_database.dart';
import 'package:gesco/data/modeles_donnees.dart';
import 'package:gesco/data/modeles_securite.dart';
import 'package:gesco/domain/calendrier.dart';
import 'package:gesco/domain/modeles.dart';
import 'package:gesco/domain/permissions.dart';
import 'package:gesco/import_export/export_base_externe.dart';
import 'package:gesco/import_export/service_export.dart';
import 'package:gesco/tableur/xlsx.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Matcher erreurContenant(String texte) => throwsA(
      isA<ErreurGesco>().having((e) => e.message, 'message', contains(texte)),
    );

/// Échange avec une autre base de données : tables à plat, Excel et JSON.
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

  setUp(() async {
    gdb = await GescoDatabase.ouvrir(
      fabrique: databaseFactoryFfi,
      chemin: inMemoryDatabasePath,
    );
    s = Services(gdb, session: Session.sansControle(), iterations: 2);
    service = ServiceExport(s, maintenant: () => instant);
    dossier = Directory.systemTemp.createTempSync('gesco_echange_');

    await s.etablissements.enregistrer(const Etablissement(
      nom: 'Groupe Scolaire Test',
      adresse: 'Conakry',
      directeur: 'M. Camara',
    ));
    annee = (await s.annees.creer('2026-2027', activer: true)).id;

    // Calendriers par défaut des cycles : semestres avec compositions au
    // collège, compositions au primaire.
    classeCollege = (await s.classes.creer(anneeId: annee, nom: '7e A', niveauCode: 7)).id;
    classePrimaire = (await s.classes.creer(anneeId: annee, nom: 'CE1 B', niveauCode: 3)).id;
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
          anneeId: annee,
          classeId: classe,
        );
    barry = await inscrire('2026-0001', 'BARRY', 'Mamadou', 'M', classeCollege);
    diallo = await inscrire('2026-0002', 'DIALLO', 'Aminata', 'F', classeCollege);
    sow = await inscrire('2026-0003', 'SOW', 'Ibrahima', 'M', classeCollege);
    camara = await inscrire('2026-0004', 'CAMARA', 'Fatou', 'F', classePrimaire);
    await s.eleves.enregistrerSortie(sow, StatutInscription.depart, motif: 'Déménagement');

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

  Future<PaquetEchange> paquet({bool matieres = true}) async =>
      (await service.construireEchange(anneeId: annee, avecMoyennesMatieres: matieres)).paquet;

  Map<String, Object?> ligneOu(
    PaquetEchange p,
    String table,
    Map<String, Object?> criteres,
  ) {
    final trouvees = [
      for (final l in p.table(table).enregistrements)
        if (criteres.entries.every((c) => l[c.key] == c.value)) l,
    ];
    expect(trouvees, hasLength(1), reason: '$table $criteres');
    return trouvees.single;
  }

  group('contenu des tables', () {
    test('les neuf tables, dans l\'ordre, avec des lignes aussi larges que leurs colonnes',
        () async {
      final p = await paquet();
      expect([for (final t in p.tables) t.nom], [
        'etablissement',
        'classes',
        'matieres',
        'eleves',
        'notes',
        'moyennes',
        'moyennes_matieres',
        'methodes_calcul',
        'periodes',
      ]);
      for (final t in p.tables) {
        expect(t.colonnes.map((c) => c.nom).toSet(), hasLength(t.colonnes.length),
            reason: 'colonnes uniques dans ${t.nom}');
        for (final c in t.colonnes) {
          expect(c.description, isNotEmpty, reason: '${t.nom}.${c.nom}');
        }
        for (final l in t.lignes) {
          expect(l, hasLength(t.colonnes.length), reason: t.nom);
        }
      }
    });

    test('établissement, classes et matières', () async {
      final p = await paquet();
      final e = p.table('etablissement').enregistrements.single;
      expect(e['nom'], 'Groupe Scolaire Test');
      expect(e['annee_scolaire'], '2026-2027');
      expect(e['adresse'], 'Conakry');
      expect(e['directeur'], 'M. Camara');

      final college = ligneOu(p, 'classes', {'nom': '7e A'});
      expect(college['classe_id'], classeCollege);
      expect(college['niveau_code'], 7);
      expect(college['cycle'], 'college');
      expect(college['option'], '');
      expect(college['effectif_inscrits'], 2, reason: 'SOW est parti');
      expect(college['effectif_total'], 3);
      final primaire = ligneOu(p, 'classes', {'nom': 'CE1 B'});
      expect(primaire['cycle'], 'primaire');
      expect(primaire['effectif_inscrits'], 1);

      expect(p.table('matieres').nbLignes, 3);
      final m = ligneOu(p, 'matieres', {'matiere_id': maths});
      expect(m['nom'], 'Maths');
      expect(m['coefficient'], 2.0);
      expect(m['bareme'], 20);
      expect(m['facultative'], 0);
      expect(m['classe'], '7e A');
    });

    test('élèves : fiche complète, triés par classe puis par nom, partis inclus', () async {
      final p = await paquet();
      final eleves = p.table('eleves').enregistrements;
      expect([for (final e in eleves) e['matricule']],
          ['2026-0001', '2026-0002', '2026-0003', '2026-0004']);
      final barryLigne = eleves.first;
      expect(barryLigne['inscription_id'], barry);
      expect(barryLigne['nom'], 'BARRY');
      expect(barryLigne['prenom'], 'Mamadou');
      expect(barryLigne['sexe'], 'M');
      expect(barryLigne['date_naissance'], '2011-03-05');
      expect(barryLigne['lieu_naissance'], 'Conakry');
      expect(barryLigne['nom_pere'], 'Père BARRY');
      expect(barryLigne['contact_parent'], '620000000');
      expect(barryLigne['classe'], '7e A');
      expect(barryLigne['statut'], 'inscrit');
      expect(ligneOu(p, 'eleves', {'inscription_id': sow})['statut'], 'depart');
      expect(ligneOu(p, 'eleves', {'inscription_id': camara})['classe'], 'CE1 B');
    });

    test('notes : une ligne par case saisie, l\'absent sans note', () async {
      final p = await paquet();
      expect(p.table('notes').nbLignes, 6);
      final n = ligneOu(p, 'notes', {'inscription_id': barry, 'matiere_id': maths, 'mois': 11});
      expect(n['etat'], 'saisie');
      expect(n['note_sur_20'], 16.0);
      expect(n['libelle_mois'], 'Novembre');
      expect(n['matricule'], '2026-0001');
      expect(n['note_saisie'], isNull, reason: 'saisie sur 20 : rien à rappeler');
      expect(n['bareme_saisie'], isNull);
      expect(ligneOu(p, 'notes', {'inscription_id': barry, 'mois': 1})['note_sur_20'], 18.0);
      final absent =
          ligneOu(p, 'notes', {'inscription_id': diallo, 'matiere_id': francais, 'mois': 11});
      expect(absent['etat'], 'absent');
      expect(absent['note_sur_20'], isNull);
      expect(ligneOu(p, 'notes', {'inscription_id': camara, 'mois': 12})['note_sur_20'], 15.0);
    });

    test('moyennes : valeurs connues, rang et élève parti sans rang', () async {
      final p = await paquet();
      // Novembre : BARRY (16 × coef 2 + 14 × coef 1) ÷ 3 = 15,33 ; DIALLO 8 (absent exclu).
      final b = ligneOu(p, 'moyennes', {'inscription_id': barry, 'etendue': 'm11'});
      expect(b['moyenne'], closeTo(15.33, 0.001));
      expect(b['rang'], 1);
      expect(b['type_etendue'], 'mois');
      expect(b['libelle_etendue'], 'Novembre');
      expect(b['incomplet'], isNotNull);
      final d = ligneOu(p, 'moyennes', {'inscription_id': diallo, 'etendue': 'm11'});
      expect(d['moyenne'], closeTo(8.0, 0.001));
      expect(d['rang'], 2);
      final parti = ligneOu(p, 'moyennes', {'inscription_id': sow, 'etendue': 'm11'});
      expect(parti['moyenne'], isNull);
      expect(parti['rang'], isNull);
      expect(parti['statut'], 'depart');
      // La composition 1 (janvier) du collège : la moyenne de BARRY est 18.
      final janvier = ligneOu(p, 'moyennes', {'inscription_id': barry, 'etendue': 'm1'});
      expect(janvier['moyenne'], closeTo(18.0, 0.001));
      expect(janvier['libelle_etendue'], contains('Compo 1'));
    });

    test('chaque moyenne exportée est celle du moteur de calcul', () async {
      final p = await paquet();
      final calculs = await chargerToutesLesClasses(s, annee);
      var verifiees = 0;
      for (final c in calculs) {
        final etendues = <String, Portee>{
          for (final m in c.calendrier.moisDeSaisie) 'm$m': Portee.mois(m),
          for (final per in c.calendrier.periodes) per.cle: Portee.periode(per),
          cleAnnee: const Portee.annee(),
        };
        for (final et in etendues.entries) {
          for (final r in c.resultats(et.value)) {
            final l = ligneOu(p, 'moyennes', {'inscription_id': r.inscriptionId, 'etendue': et.key});
            expect(l['moyenne'], r.moyenne == null ? isNull : closeTo(r.moyenne! / 100, 0.0001),
                reason: '${c.classe.classe.nom} ${et.key} ${r.inscriptionId}');
            expect(l['rang'], r.rang);
            expect(l['mention'], r.mention);
            expect(l['decision'], r.decision);
            verifiees++;
          }
        }
      }
      // Collège : 3 élèves × (9 mois + 2 semestres + année) ; primaire : 1 × (3 + 3 + 1).
      expect(verifiees, 3 * 12 + 1 * 7);
      expect(p.table('moyennes').nbLignes, verifiees);
    });

    test('moyennes par matière : note et rang dans la matière', () async {
      final p = await paquet();
      final b = ligneOu(p, 'moyennes_matieres',
          {'inscription_id': barry, 'matiere_id': maths, 'etendue': 'm11'});
      expect(b['note_sur_20'], 16.0);
      expect(b['rang_matiere'], 1);
      final d = ligneOu(p, 'moyennes_matieres',
          {'inscription_id': diallo, 'matiere_id': maths, 'etendue': 'm11'});
      expect(d['note_sur_20'], 8.0);
      expect(d['rang_matiere'], 2);
      // L'absent n'a pas de note en français : pas de ligne pour lui.
      expect(
        p.table('moyennes_matieres').enregistrements.where(
            (l) => l['inscription_id'] == diallo && l['matiere_id'] == francais),
        isEmpty,
      );
    });

    test('sans le détail par matière, la table est vide mais présente', () async {
      final p = await paquet(matieres: false);
      expect(p.table('moyennes_matieres').nbLignes, 0);
      expect(p.table('moyennes_matieres').colonnes, isNotEmpty);
      expect(p.table('moyennes').nbLignes, greaterThan(0));
    });

    test('méthodes de calcul et périodes de chaque cycle', () async {
      final p = await paquet();
      final college = ligneOu(p, 'methodes_calcul', {'cycle': 'college'});
      expect(college['methode'], 'semestres_compo');
      expect(college['ponderee'], 1);
      expect(college['description'], '2 semestres avec compositions');
      expect(college['formule'], contains('(2 × composition'));
      final primaire = ligneOu(p, 'methodes_calcul', {'cycle': 'primaire'});
      expect(primaire['methode'], 'compositions');
      expect(primaire['description'], '3 compositions');
      expect(p.table('methodes_calcul').nbLignes, 2);

      final periodes = p.table('periodes').enregistrements;
      expect(periodes.where((l) => l['cycle'] == 'college'), hasLength(2));
      expect(periodes.where((l) => l['cycle'] == 'primaire'), hasLength(3));
      final s1 = periodes.firstWhere(
          (l) => l['cycle'] == 'college' && l['libelle'] == 'Semestre 1');
      expect(s1['mois'], '10,11,12,1');
      expect(s1['mois_composition'], 1);
      expect(s1['poids_composition'], 2);
    });
  });

  group('fichiers', () {
    test('classeur : LISEZ-MOI puis une feuille par table, lignes identiques', () async {
      final f = await service.construireEchange(anneeId: annee);
      final lu = lireClasseur(f.classeur);
      expect([for (final x in lu.feuilles) x.nom],
          [feuilleLisezMoi, for (final t in f.paquet.tables) t.nom]);
      for (final t in f.paquet.tables) {
        final feuille = lu.feuille(t.nom)!;
        expect(feuille.nbLignes - 1, t.nbLignes, reason: t.nom);
        // La première ligne porte les noms des colonnes.
        expect([for (var i = 0; i < t.colonnes.length; i++) feuille.cellule(0, i).texte],
            [for (final c in t.colonnes) c.nom]);
      }
      // Valeurs lues comme des nombres, matricule lu comme du texte.
      final eleves = lu.feuille('eleves')!;
      final colMatricule = f.paquet.table('eleves').colonnes.indexWhere((c) => c.nom == 'matricule');
      expect(eleves.cellule(1, colMatricule).texte, '2026-0001');
      final notes = lu.feuille('notes')!;
      final colNote = f.paquet.table('notes').colonnes.indexWhere((c) => c.nom == 'note_sur_20');
      expect(notes.cellule(1, colNote).nombre, isNotNull);
    });

    test('feuille LISEZ-MOI : chaque table et chaque colonne sont expliquées', () async {
      final f = await service.construireEchange(anneeId: annee);
      final lu = lireClasseur(f.classeur);
      final texte = [
        for (final l in lu.feuille(feuilleLisezMoi)!.lignes) l.map((c) => c.texte).join(' | '),
      ].join('\n');
      expect(texte, contains('Groupe Scolaire Test'));
      expect(texte, contains('2026-2027'));
      for (final t in f.paquet.tables) {
        expect(texte, contains(t.nom));
        for (final c in t.colonnes) {
          expect(texte, contains(c.nom), reason: '${t.nom}.${c.nom}');
        }
      }
      expect(texte, contains('matricule'));
    });

    test('JSON : format, version et les mêmes lignes que le classeur', () async {
      final f = await service.construireEchange(anneeId: annee);
      final json = jsonDecode(utf8.decode(f.json!)) as Map<String, dynamic>;
      expect(json['format'], identifiantFormatEchange);
      expect(json['version_format'], versionFormatEchange);
      expect(json['application'], 'GESCO');
      expect(json['etablissement'], 'Groupe Scolaire Test');
      expect(json['annee_scolaire'], '2026-2027');
      expect(json['genere_le'], '2026-11-22T10:30:15.000');
      expect(json['notes_de_lecture'], isNotEmpty);
      final tables = json['tables'] as Map<String, dynamic>;
      expect(tables.keys.toList(), [for (final t in f.paquet.tables) t.nom]);
      for (final t in f.paquet.tables) {
        final table = tables[t.nom] as Map<String, dynamic>;
        expect((table['lignes'] as List).length, t.nbLignes, reason: t.nom);
        expect([for (final c in table['colonnes'] as List) (c as Map)['nom']],
            [for (final c in t.colonnes) c.nom]);
      }
      final eleves = (tables['eleves'] as Map<String, dynamic>)['lignes'] as List;
      expect((eleves.first as Map)['matricule'], '2026-0001');
      final notes = (tables['notes'] as Map<String, dynamic>)['lignes'] as List;
      final absent = notes.cast<Map<String, dynamic>>().firstWhere((l) => l['etat'] == 'absent');
      expect(absent['note_sur_20'], isNull);
      final note16 = notes.cast<Map<String, dynamic>>().firstWhere(
          (l) => l['inscription_id'] == barry && l['matiere_id'] == maths && l['mois'] == 11);
      expect(note16['note_sur_20'], 16.0);
    });

    test('sans JSON : seul le classeur est produit', () async {
      final f = await service.construireEchange(anneeId: annee, avecJson: false);
      expect(f.json, isNull);
      final e = await service.enregistrerEchange(f, dossier: dossier);
      expect(e.json, isNull);
      expect(dossier.listSync().whereType<File>().map((x) => x.path.split(Platform.pathSeparator).last),
          [e.classeur.path.split(Platform.pathSeparator).last]);
    });

    test('enregistrement : deux fichiers relus, jamais écrasés', () async {
      final f = await service.construireEchange(anneeId: annee);
      final e = await service.enregistrerEchange(f, dossier: dossier);
      expect(e.classeur.existsSync(), isTrue);
      expect(e.classeur.path, endsWith('.xlsx'));
      expect(e.json!.existsSync(), isTrue);
      expect(e.json!.path, endsWith('.json'));
      expect(e.lignesParTable, f.paquet.lignesParTable);
      expect(e.nbLignes, f.paquet.lignesParTable.values.reduce((a, b) => a + b));
      expect(e.classeur.path, endsWith('Echange_base_de_donnees_2026-2027_20261122-103015.xlsx'));
      expect(e.json!.path, endsWith('Echange_base_de_donnees_2026-2027_20261122-103015.json'));

      final copie = await service.enregistrerEchange(f, dossier: dossier);
      expect(copie.classeur.path, isNot(e.classeur.path));
      expect(copie.json!.path, isNot(e.json!.path));
      expect(dossier.listSync().whereType<File>(), hasLength(4));
      // Les fichiers enregistrés se relisent.
      expect(lireClasseur(await e.classeur.readAsBytes()).feuilles, hasLength(10));
      final json = jsonDecode(utf8.decode(await e.json!.readAsBytes())) as Map<String, dynamic>;
      expect(json['format'], identifiantFormatEchange);
    });

    test('journal : l\'export est noté', () async {
      await service.construireEchange(anneeId: annee);
      final lignes = await gdb.db.query(
        'journal',
        where: "action = 'export' AND entite = 'echange'",
      );
      expect(lignes.length, 1);
      expect(lignes.single['details'], contains('9 tables'));
      expect(lignes.single['details'], contains('Excel et JSON'));
    });
  });

  group('refus', () {
    test('sans élève inscrit : message clair', () async {
      final vide = await GescoDatabase.ouvrir(
        fabrique: databaseFactoryFfi,
        chemin: inMemoryDatabasePath,
      );
      addTearDown(vide.fermer);
      final sv = Services(vide, session: Session.sansControle(), iterations: 2);
      final a = (await sv.annees.creer('2026-2027', activer: true)).id;
      await sv.classes.creer(anneeId: a, nom: '7e A', niveauCode: 7);
      expect(() => ServiceExport(sv).construireEchange(anneeId: a), erreurContenant('Aucun élève'));
    });

    test('sans classe : message clair', () async {
      final vide = await GescoDatabase.ouvrir(
        fabrique: databaseFactoryFfi,
        chemin: inMemoryDatabasePath,
      );
      addTearDown(vide.fermer);
      final sv = Services(vide, session: Session.sansControle(), iterations: 2);
      final a = (await sv.annees.creer('2026-2027', activer: true)).id;
      expect(() => ServiceExport(sv).construireEchange(anneeId: a), erreurContenant('Aucune classe'));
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
      expect(() => restreint.construireEchange(anneeId: annee), erreurContenant('autorisation'));
    });

    test('année inconnue : message clair', () async {
      expect(() => service.construireEchange(anneeId: 9999), erreurContenant('introuvable'));
    });
  });
}
