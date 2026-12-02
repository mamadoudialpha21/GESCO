# Accès à GESCO : comptes, utilisation sans compte, récupération

Ce document décrit comment on entre dans GESCO, ce que protège (et ne protège pas) un
mot de passe, et comment retrouver l'accès. Tout est local : aucun serveur, aucun
compte en ligne.

## 1. Premier démarrage : deux choix

À la toute première ouverture, GESCO propose :

| Choix | Effet |
|---|---|
| **Créer un administrateur** | Identifiant + mot de passe (6 caractères minimum, les mots de passe trop courants sont refusés). GESCO affiche **une seule fois** un code de récupération (16 caractères) : il faut cocher « J'ai noté ce code » pour continuer. Ensuite, une connexion est demandée à chaque ouverture. |
| **Utiliser sans compte** | Après une confirmation (l'écran explique que toute personne qui ouvre GESCO sur cet ordinateur voit et modifie tout), GESCO s'ouvre directement, sans identifiant ni mot de passe, à chaque démarrage. |

« Annuler » dans la confirmation ne change rien : le choix reste à faire.

## 2. Utilisation sans compte

* Aucune connexion, aucun verrouillage par inactivité ; toutes les fonctions sont
  disponibles (équivalent d'un administrateur).
* L'en-tête affiche « Sans compte » (un clic mène à la page Sécurité).
* Le **journal** et l'**historique des notes** continuent d'être tenus ; chaque ligne
  est signée « Sans compte » (au lieu d'un nom). Le journal des connexions note le choix
  (« Utilisation sans compte choisie »).
* Page **Sécurité** : onglets **Accès**, **Sauvegardes**, **Journal**, **Connexions** et
  **Historique des notes**. Les onglets « Comptes » et « Mon compte » n'existent pas sans
  compte.
* Le choix est mémorisé dans la base (réglage `securite.sans_compte` = `1`). Il est donc
  conservé par les sauvegardes et les restaurations : une sauvegarde faite sans compte,
  restaurée, redonne un GESCO sans compte (tant qu'aucun compte n'existe dans cette base).

### Passer aux comptes plus tard

Sécurité > Accès > **Créer un administrateur…**

1. Formulaire (nom, identifiant, mot de passe) : « Retour » est possible tant que le
   compte n'est pas créé.
2. Le code de récupération s'affiche une seule fois. Dès cet instant, on ne peut plus
   revenir en arrière : il faut cocher la case puis « Commencer ».
3. GESCO ouvre la session de l'administrateur ; la connexion est exigée à partir de
   maintenant.

**Aucune donnée n'est modifiée ni supprimée** : élèves, notes, bulletins, paramètres et
journaux saisis sans compte sont conservés tels quels (les lignes déjà signées
« Sans compte » le restent). Le journal des connexions note « Comptes activés après une
utilisation sans compte ».

Si GESCO est fermé après la création du compte mais avant d'avoir noté le code, le
compte existe : la connexion est exigée au démarrage suivant. Une fois connecté,
l'administrateur peut générer un nouveau code (Sécurité > Comptes > « Générer un nouveau
code »).

### Garde-fous

* « Utiliser sans compte » est refusé dès qu'un compte existe (le dépôt de données refuse
  aussi, même si l'écran était resté ouvert).
* Si un compte existe alors que le réglage « sans compte » est encore dans la base
  (par exemple après une restauration d'une base qui contient des comptes), **la
  connexion est exigée** : le réglage est ignoré.
* Créer un administrateur n'est possible que s'il n'y a aucun compte.
* Après une restauration, GESCO redémarre sur la base restaurée : sa propre règle
  s'applique (comptes → connexion ; aucun compte et réglage présent → sans compte ; ni
  l'un ni l'autre → écran de premier démarrage).

## 3. Avec des comptes

Rôles : Administrateur, Direction, Saisie, Consultation ; permissions par utilisateur.
Mots de passe hachés (PBKDF2-SHA256, sel propre à chaque compte) ; 5 échecs de connexion
verrouillent le compte pendant 5 minutes ; verrouillage automatique après inactivité
(délai réglable dans Sécurité > Mon compte). Journal, journal des connexions et
historique des notes indiquent qui a fait quoi.

## 4. Mot de passe de l'administrateur perdu

Dans l'ordre :

1. **Code de récupération** (écran de connexion > « Mot de passe oublié
   (administrateur) »). Il faut l'identifiant de l'administrateur, le code remis à la
   création et un nouveau mot de passe. Le code ne sert **qu'une fois** : GESCO en
   affiche un nouveau, à noter. Il est stocké haché (jamais en clair). 5 codes faux de
   suite bloquent la récupération pendant 15 minutes. Les données ne sont ni lues ni
   modifiées.
2. **Un autre administrateur** : il peut réinitialiser le mot de passe d'un compte
   (Sécurité > Comptes) ; il peut aussi générer un nouveau code de récupération. C'est
   pourquoi il est recommandé de créer **un deuxième administrateur** (par exemple le
   directeur et son adjoint).
3. **Une sauvegarde** faite avant la perte reste utilisable, mais elle contient les mêmes
   comptes : la restaurer ne contourne pas le mot de passe.

### Limite assumée

Si le mot de passe **et** le code de récupération sont perdus et qu'il n'existe pas de
second administrateur, **GESCO ne propose aucun moyen de contournement** : un tel moyen
serait aussi un moyen d'entrer pour n'importe qui disposant de l'ordinateur, ce qui
exposerait les données des élèves. Le fichier de la base reste sur l'ordinateur ; il
n'est pas chiffré (voir ci-dessous).

## 5. Ce que la protection par mot de passe ne couvre pas

* La base de données est un fichier ordinaire (SQLite, **non chiffré**). Un mot de passe
  GESCO empêche d'utiliser l'application, pas de copier ou d'ouvrir le fichier avec un
  autre outil par quelqu'un qui a accès au disque de l'ordinateur ou à une sauvegarde.
* Les sauvegardes et les exports (Excel, CSV, PDF) copient des données hors de GESCO :
  garder les clés USB et les dossiers d'export en lieu sûr.
* Pour limiter l'accès au fichier, utiliser aussi une session Windows protégée par mot de
  passe, et, si nécessaire, le chiffrement du disque du système (BitLocker ou
  équivalent).

## 6. Vérifié par des tests automatiques / à essayer à la main

Vérifié par les tests (voir `test/app/acces_sans_compte_test.dart`,
`test/ui/acces_test.dart`) : choix au premier démarrage, annulation, mémorisation et
réouverture sans compte, signature « Sans compte » du journal, refus quand un compte
existe, réglage ignoré quand un compte existe, activation des comptes avec conservation
des données, connexion exigée ensuite, code de récupération à usage unique, en-tête
« Sans compte », onglet « Accès ».

À essayer à la main (non couvert par un test automatique) : l'aspect des écrans sur un
vrai Windows, le comportement avec une vraie sauvegarde restaurée (comptes ↔ sans compte)
et la fermeture de GESCO au milieu de l'activation des comptes.
