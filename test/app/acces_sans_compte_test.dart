import 'package:flutter_test/flutter_test.dart';
import 'package:gesco/app/acces.dart';
import 'package:gesco/app/services.dart';
import 'package:gesco/app/session.dart';
import 'package:gesco/data/depots/parametre_depot.dart';
import 'package:gesco/data/erreurs.dart';
import 'package:gesco/data/gesco_database.dart';
import 'package:gesco/domain/permissions.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Utilisation sans compte : choix au premier démarrage, passage ultérieur aux
/// comptes, et garde-fous (un compte existant impose toujours la connexion).
void main() {
  sqfliteFfiInit();

  late GescoDatabase gdb;

  setUp(() async {
    gdb = await GescoDatabase.ouvrir(
      fabrique: databaseFactoryFfi,
      chemin: inMemoryDatabasePath,
    );
  });

  tearDown(() async {
    await gdb.fermer();
  });

  /// Un démarrage de l'application sur la même base : nouveaux services,
  /// nouvelle session, état d'accès relu dans la base.
  Future<Acces> demarrer() async {
    final acces = Acces(Services(gdb, session: Session(), iterations: 2));
    await acces.charger();
    return acces;
  }

  Future<List<String>> evenementsConnexion() async => [
        for (final l in await gdb.db.query('journal_connexion', orderBy: 'id'))
          l['evenement'] as String,
      ];

  Matcher erreurContenant(String texte) => throwsA(
        isA<ErreurGesco>().having((e) => e.message, 'message', contains(texte)),
      );

  group('Choix « Utiliser sans compte »', () {
    test('une base neuve : aucun compte, et la connexion reste exigée', () async {
      final acces = await demarrer();
      expect(acces.aucunCompte, isTrue);
      expect(acces.sansCompte, isFalse);
      expect(acces.session.controle, isTrue);
      expect(acces.session.connectee, isFalse);
      expect(acces.session.peut(Permission.notesSaisir), isFalse);
    });

    test('GESCO s\'ouvre sans connexion et tout est permis', () async {
      final acces = await demarrer();
      await acces.utiliserSansCompte();
      final session = acces.session;
      expect(acces.sansCompte, isTrue);
      expect(session.sansCompte, isTrue);
      expect(session.controle, isFalse);
      expect(session.connectee, isTrue);
      expect(session.aUtilisateur, isTrue);
      expect(session.enseignantLimite, isNull);
      for (final p in Permission.values) {
        expect(session.peut(p), isTrue, reason: p.name);
      }
    });

    test('le choix est écrit dans la base, sans créer de compte', () async {
      final acces = await demarrer();
      await acces.utiliserSansCompte();

      expect(await acces.services.parametres.lire(CleParametre.modeSansCompte), '1');
      expect(await acces.services.utilisateurs.compter(), 0);
      final contexte = await gdb.db.query('contexte');
      expect(contexte.single['utilisateur_id'], isNull);
      expect(contexte.single['utilisateur_nom'], 'Sans compte');
      expect(await evenementsConnexion(), ['sans_compte']);
    });

    test('au démarrage suivant, GESCO s\'ouvre directement', () async {
      await (await demarrer()).utiliserSansCompte();

      final suite = await demarrer();
      expect(suite.sansCompte, isTrue);
      expect(suite.session.controle, isFalse);
      expect(suite.session.connectee, isTrue);
      expect(await evenementsConnexion(), ['sans_compte'],
          reason: 'le choix n\'est inscrit qu\'une fois');
    });

    test('le journal signe « Sans compte »', () async {
      final acces = await demarrer();
      await acces.utiliserSansCompte();
      final avant = (await gdb.db.query('journal')).length;

      await acces.services.annees.creer('2026-2027', activer: true);

      final lignes = (await gdb.db.query('journal', orderBy: 'id')).skip(avant).toList();
      expect(lignes, isNotEmpty);
      expect({for (final l in lignes) l['utilisateur_nom']}, {'Sans compte'});
      expect({for (final l in lignes) l['utilisateur_id']}, {null});
    });

    test('sans le choix, créer une année est refusé tant qu\'on n\'est pas connecté', () async {
      final acces = await demarrer();
      await expectLater(
        acces.services.annees.creer('2026-2027'),
        erreurContenant('Connectez-vous'),
      );
    });

    test('refusé dès qu\'un compte existe : rien n\'est écrit', () async {
      final acces = await demarrer();
      await acces.services.utilisateurs.creerPremierAdministrateur(
        identifiant: 'admin',
        motDePasse: 'Tombolia26',
      );
      // L'état en mémoire n'a pas encore été relu : le dépôt refuse aussi.
      expect(acces.aucunCompte, isTrue);
      await expectLater(acces.utiliserSansCompte(), erreurContenant('existent déjà'));

      final relu = await demarrer();
      await expectLater(relu.utiliserSansCompte(), erreurContenant('existent déjà'));
      expect(relu.sansCompte, isFalse);
      expect(await relu.services.parametres.lire(CleParametre.modeSansCompte), isNull);
      expect(await evenementsConnexion(), isNot(contains('sans_compte')));
    });

    test('un compte existant impose la connexion, même si le réglage est resté', () async {
      final acces = await demarrer();
      await acces.utiliserSansCompte();
      // Cas anormal : un compte apparaît alors que le réglage est toujours là
      // (par exemple une base restaurée à la main).
      await acces.services.utilisateurs.creerPremierAdministrateur(
        identifiant: 'admin',
        motDePasse: 'Tombolia26',
      );
      expect(await acces.services.parametres.lire(CleParametre.modeSansCompte), '1');

      final suite = await demarrer();
      expect(suite.aucunCompte, isFalse);
      expect(suite.sansCompte, isFalse);
      expect(suite.session.controle, isTrue);
      expect(suite.session.connectee, isFalse);
      expect(suite.session.peut(Permission.notesVoir), isFalse);
    });
  });

  group('Passer des comptes sans perdre de données', () {
    test('l\'administrateur est créé, GESCO reste ouvert jusqu\'à la note du code', () async {
      final acces = await demarrer();
      await acces.utiliserSansCompte();
      final annee = await acces.services.annees.creer('2026-2027', activer: true);
      final classe = await acces.services.classes.creer(
        anneeId: annee.id,
        nom: '10e A',
        niveauCode: 10,
      );

      final r = await acces.activerLesComptes(
        identifiant: 'admin',
        nomComplet: 'Directeur Test',
        motDePasse: 'Tombolia26',
      );

      expect(r.utilisateur.role, RoleUtilisateur.administrateur);
      expect(r.codeRecuperation, matches(RegExp(r'^[A-Z2-9]{4}(-[A-Z2-9]{4}){3}$')));
      expect(acces.session.sansCompte, isTrue, reason: 'le code n\'est pas encore noté');
      expect(acces.session.controle, isFalse);
      expect(await acces.services.parametres.lire(CleParametre.modeSansCompte), isNull);

      await acces.terminerActivationDesComptes(r.utilisateur);

      expect(acces.sansCompte, isFalse);
      expect(acces.session.controle, isTrue);
      expect(acces.session.utilisateur!.identifiant, 'admin');
      expect(acces.session.connectee, isTrue);
      expect(acces.session.peut(Permission.utilisateursGerer), isTrue);

      final contexte = await gdb.db.query('contexte');
      expect(contexte.single['utilisateur_nom'], 'Directeur Test');
      expect(
        await evenementsConnexion(),
        ['sans_compte', 'creation_compte', 'activation_comptes'],
      );

      // Les données saisies sans compte sont toujours là.
      final classes = await gdb.db.query('classe', where: 'id = ?', whereArgs: [classe.id]);
      expect(classes.single['nom'], '10e A');
      expect((await gdb.db.query('annee_scolaire')).single['libelle'], '2026-2027');
    });

    test('les écritures faites sans compte gardent leur signature « Sans compte »', () async {
      final acces = await demarrer();
      await acces.utiliserSansCompte();
      await acces.services.annees.creer('2026-2027', activer: true);
      final r = await acces.activerLesComptes(
        identifiant: 'admin',
        nomComplet: 'Directeur Test',
        motDePasse: 'Tombolia26',
      );
      await acces.terminerActivationDesComptes(r.utilisateur);
      await acces.services.annees.creer('2027-2028');

      final noms = [
        for (final l in await gdb.db.query('journal', orderBy: 'id')) l['utilisateur_nom'],
      ];
      expect(noms, contains('Sans compte'));
      expect(noms.last, 'Directeur Test');
    });

    test('après l\'activation, un redémarrage demande la connexion', () async {
      final acces = await demarrer();
      await acces.utiliserSansCompte();
      final r = await acces.activerLesComptes(
        identifiant: 'admin',
        nomComplet: '',
        motDePasse: 'Tombolia26',
      );
      await acces.terminerActivationDesComptes(r.utilisateur);

      final suite = await demarrer();
      expect(suite.aucunCompte, isFalse);
      expect(suite.sansCompte, isFalse);
      expect(suite.session.controle, isTrue);
      expect(suite.session.utilisateur, isNull);
      expect(suite.session.connectee, isFalse);
      await expectLater(suite.seConnecter('admin', 'mauvais'), throwsA(isA<ErreurGesco>()));
      await suite.seConnecter('admin', 'Tombolia26');
      expect(suite.session.utilisateur!.identifiant, 'admin');
    });

    test('fermé avant d\'avoir noté le code : la connexion est exigée au redémarrage', () async {
      final acces = await demarrer();
      await acces.utiliserSansCompte();
      await acces.activerLesComptes(identifiant: 'admin', nomComplet: '', motDePasse: 'Tombolia26');
      // L'application est fermée ici, sans terminerActivationDesComptes.

      final suite = await demarrer();
      expect(suite.sansCompte, isFalse);
      expect(suite.session.controle, isTrue);
      expect(suite.session.connectee, isFalse);
      await suite.seConnecter('admin', 'Tombolia26');
      // Le code montré n'a pas été noté : un administrateur en génère un autre.
      final nouveau = await suite.services.utilisateurs.nouveauCodeRecuperation();
      expect(nouveau, matches(RegExp(r'^[A-Z2-9]{4}(-[A-Z2-9]{4}){3}$')));
    });

    test('le code de récupération remis à l\'activation fonctionne une fois', () async {
      final acces = await demarrer();
      await acces.utiliserSansCompte();
      final r = await acces.activerLesComptes(
        identifiant: 'admin',
        nomComplet: '',
        motDePasse: 'Tombolia26',
      );
      await acces.terminerActivationDesComptes(r.utilisateur);

      final suite = await demarrer();
      final nouveauCode = await suite.recuperer(
        identifiant: 'admin',
        code: r.codeRecuperation,
        nouveauMotDePasse: 'Retrouve2027',
      );
      expect(nouveauCode, isNot(r.codeRecuperation));
      await suite.seConnecter('admin', 'Retrouve2027');
      expect(suite.session.utilisateur!.identifiant, 'admin');

      await expectLater(
        suite.recuperer(
          identifiant: 'admin',
          code: r.codeRecuperation,
          nouveauMotDePasse: 'Autre2027x',
        ),
        erreurContenant('Code de récupération incorrect'),
      );
    });

    test('activer les comptes est refusé quand GESCO n\'est pas utilisé sans compte', () async {
      final acces = await demarrer();
      await expectLater(
        acces.activerLesComptes(identifiant: 'admin', nomComplet: '', motDePasse: 'Tombolia26'),
        erreurContenant('pas utilisé sans compte'),
      );
      expect(await acces.services.utilisateurs.compter(), 0);
    });

    test('un mot de passe refusé laisse GESCO sans compte, sans rien créer', () async {
      final acces = await demarrer();
      await acces.utiliserSansCompte();
      await expectLater(
        acces.activerLesComptes(identifiant: 'admin', nomComplet: '', motDePasse: '123456'),
        throwsA(isA<ErreurGesco>()),
      );
      expect(acces.sansCompte, isTrue);
      expect(acces.aucunCompte, isTrue);
      expect(await acces.services.utilisateurs.compter(), 0);
      expect(await acces.services.parametres.lire(CleParametre.modeSansCompte), '1');
    });
  });

  group('Session', () {
    test('sans contrôle (tests, outils) : le mode sans compte ne change rien', () {
      final s = Session.sansControle();
      s.utiliserSansCompte();
      expect(s.sansCompte, isFalse);
      expect(s.avecComptes, isFalse);
      expect(s.controle, isFalse);
      expect(s.connectee, isTrue);
    });

    test('utiliserSansCompte puis exigerLesComptes : notifie et rétablit le contrôle', () {
      final s = Session();
      var appels = 0;
      s.addListener(() => appels++);
      s.utiliserSansCompte();
      expect(s.controle, isFalse);
      s.utiliserSansCompte();
      expect(appels, 1, reason: 'sans effet la seconde fois');
      s.exigerLesComptes();
      expect(s.controle, isTrue);
      expect(s.connectee, isFalse);
      expect(appels, 2);
      s.exigerLesComptes();
      expect(appels, 2);
    });
  });
}
