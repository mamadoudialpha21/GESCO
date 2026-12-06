/// Langage des formules de calcul écrites par l'administrateur.
///
/// Une formule est un texte comme `(2 * janvier + octobre + novembre + decembre) / 3`.
/// Ce fichier ne sait rien des écoles : il lit le texte, vérifie sa syntaxe et
/// le calcule **exactement** (fractions d'entiers, aucun nombre à virgule
/// flottante). Les variables (mois, périodes) et les règles propres à GESCO sont
/// dans `formules_calcul.dart`.
///
/// Écriture :
/// - nombres : `2`, `0,5` ou `0.5` ;
/// - opérateurs : `+`, `-`, `*` (ou `×`), `/` (ou `÷`), parenthèses ;
/// - fonctions : `moy(...)` (ou `moyenne`), `somme(...)`, `min(...)`, `max(...)`
///   et `arrondi(x)` (arrondi au centième, demi vers le haut) ;
/// - les valeurs d'une fonction sont séparées par un point-virgule : `moy(a; b)`.
///   Une virgule entre deux chiffres est une virgule décimale (`moy(12,5)` est
///   la moyenne d'une seule valeur, 12,5).
///
/// Valeur manquante (note non saisie) : un calcul qui en utilise une n'a pas de
/// résultat, sauf dans `moy`, `somme`, `min` et `max` qui l'ignorent.
library;

/// Erreur dans une formule (écriture ou calcul), avec un message en français
/// destiné à l'administrateur.
class ErreurFormule implements Exception {
  const ErreurFormule(this.message, [this.position]);

  final String message;

  /// Place du problème dans le texte (0 = premier caractère), si elle est connue.
  final int? position;

  @override
  String toString() =>
      position == null ? message : '$message (caractère ${position! + 1})';
}

/// Nombre rationnel exact : numérateur et dénominateur entiers, dénominateur
/// strictement positif, fraction toujours réduite.
class Fraction implements Comparable<Fraction> {
  const Fraction._(this.numerateur, this.denominateur);

  /// Fraction [numerateur] / [denominateur]. Division par zéro et résultats trop
  /// grands pour rester exacts sont refusés ([ErreurFormule]).
  factory Fraction(int numerateur, [int denominateur = 1]) {
    if (denominateur == 0) throw const ErreurFormule('Division par zéro.');
    var n = numerateur;
    var d = denominateur;
    if (d < 0) {
      n = -n;
      d = -d;
    }
    final g = _pgcd(n.abs(), d);
    if (g > 1) {
      n = n ~/ g;
      d = d ~/ g;
    }
    if (n.abs() > _limite || d > _limite) {
      throw const ErreurFormule(
        'Le calcul est trop grand pour être fait exactement.',
      );
    }
    return Fraction._(n, d);
  }

  /// Au-delà, deux produits de fractions pourraient dépasser 64 bits.
  static const int _limite = 1000000000;

  static const Fraction zero = Fraction._(0, 1);

  final int numerateur;
  final int denominateur;

  static int _pgcd(int a, int b) {
    var x = a;
    var y = b;
    while (y != 0) {
      final reste = x % y;
      x = y;
      y = reste;
    }
    return x;
  }

  Fraction operator +(Fraction autre) => Fraction(
        numerateur * autre.denominateur + autre.numerateur * denominateur,
        denominateur * autre.denominateur,
      );

  Fraction operator -(Fraction autre) => Fraction(
        numerateur * autre.denominateur - autre.numerateur * denominateur,
        denominateur * autre.denominateur,
      );

  Fraction operator *(Fraction autre) => Fraction(
        numerateur * autre.numerateur,
        denominateur * autre.denominateur,
      );

  Fraction operator /(Fraction autre) {
    if (autre.numerateur == 0) throw const ErreurFormule('Division par zéro.');
    return Fraction(
      numerateur * autre.denominateur,
      denominateur * autre.numerateur,
    );
  }

  Fraction operator -() => Fraction._(-numerateur, denominateur);

  /// Entier le plus proche, les demis allant vers le haut (0,5 -> 1 ; -0,5 -> 0).
  int arrondiAuEntier() {
    final a = 2 * numerateur + denominateur;
    final b = 2 * denominateur;
    return (a - (a % b)) ~/ b;
  }

  /// Valeur approchée, pour l'affichage seulement.
  double get approchee => numerateur / denominateur;

  @override
  int compareTo(Fraction autre) =>
      (numerateur * autre.denominateur).compareTo(autre.numerateur * denominateur);

  @override
  bool operator ==(Object other) =>
      other is Fraction &&
      other.numerateur == numerateur &&
      other.denominateur == denominateur;

  @override
  int get hashCode => Object.hash(numerateur, denominateur);

  @override
  String toString() =>
      denominateur == 1 ? '$numerateur' : '$numerateur/$denominateur';
}

/// Plus petite et plus grande valeur que peut prendre une formule.
class Intervalle {
  const Intervalle(this.min, this.max);

  final Fraction min;
  final Fraction max;
}

/// Nom en minuscules et sans accent : « Décembre » -> « decembre ».
String normaliserNom(String texte) {
  final sortie = StringBuffer();
  for (final r in texte.toLowerCase().runes) {
    final c = String.fromCharCode(r);
    sortie.write(_sansAccent[c] ?? c);
  }
  return sortie.toString();
}

const Map<String, String> _sansAccent = {
  'à': 'a',
  'â': 'a',
  'ä': 'a',
  'é': 'e',
  'è': 'e',
  'ê': 'e',
  'ë': 'e',
  'î': 'i',
  'ï': 'i',
  'ô': 'o',
  'ö': 'o',
  'ù': 'u',
  'û': 'u',
  'ü': 'u',
  'ç': 'c',
};

// ------------------------------------------------------------ Lecture du texte

enum _Genre {
  nombre,
  identifiant,
  plus,
  moins,
  fois,
  divise,
  ouvrante,
  fermante,
  separateur,
  fin,
}

class _Jeton {
  const _Jeton(this.genre, this.texte, this.position, [this.valeur]);

  final _Genre genre;
  final String texte;
  final int position;
  final Fraction? valeur;
}

bool _estChiffre(String c) => c.length == 1 && c.codeUnitAt(0) >= 48 && c.codeUnitAt(0) <= 57;

bool _estLettre(String c) => c == '_' || c.toLowerCase() != c.toUpperCase();

List<_Jeton> _lire(String texte) {
  final jetons = <_Jeton>[];
  var i = 0;
  while (i < texte.length) {
    final c = texte[i];
    if (c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == ' ') {
      i++;
      continue;
    }
    if (_estChiffre(c)) {
      final debut = i;
      while (i < texte.length && _estChiffre(texte[i])) {
        i++;
      }
      final entier = texte.substring(debut, i);
      var decimales = '';
      // Une virgule ou un point entre deux chiffres est une virgule décimale.
      if (i + 1 < texte.length &&
          (texte[i] == ',' || texte[i] == '.') &&
          _estChiffre(texte[i + 1])) {
        i++;
        final debutDecimales = i;
        while (i < texte.length && _estChiffre(texte[i])) {
          i++;
        }
        decimales = texte.substring(debutDecimales, i);
      }
      if (entier.length + decimales.length > 9) {
        throw ErreurFormule('Nombre trop long : « ${texte.substring(debut, i)} ».', debut);
      }
      var diviseur = 1;
      for (var k = 0; k < decimales.length; k++) {
        diviseur *= 10;
      }
      jetons.add(_Jeton(
        _Genre.nombre,
        texte.substring(debut, i),
        debut,
        Fraction(int.parse('$entier$decimales'), diviseur),
      ));
      continue;
    }
    if (_estLettre(c)) {
      final debut = i;
      while (i < texte.length && (_estLettre(texte[i]) || _estChiffre(texte[i]))) {
        i++;
      }
      jetons.add(_Jeton(_Genre.identifiant, texte.substring(debut, i), debut));
      continue;
    }
    final genre = switch (c) {
      '+' => _Genre.plus,
      '-' || '−' || '–' => _Genre.moins,
      '*' || '×' => _Genre.fois,
      '/' || '÷' => _Genre.divise,
      '(' => _Genre.ouvrante,
      ')' => _Genre.fermante,
      ';' || ',' => _Genre.separateur,
      _ => null,
    };
    if (genre == null) {
      throw ErreurFormule('Caractère non autorisé : « $c ».', i);
    }
    jetons.add(_Jeton(genre, c, i));
    i++;
  }
  jetons.add(_Jeton(_Genre.fin, '', texte.length));
  return jetons;
}

// ------------------------------------------------------------------ Arbre

abstract class _Noeud {
  const _Noeud();

  /// Valeur du calcul ; null si une valeur manque. [valeur] donne celle d'une
  /// variable (null = manquante).
  Fraction? evaluer(Fraction? Function(String nom) valeur);

  void collecter(Set<String> variables);
}

class _Constante extends _Noeud {
  const _Constante(this.valeur);

  final Fraction valeur;

  @override
  Fraction? evaluer(Fraction? Function(String nom) valeur) => this.valeur;

  @override
  void collecter(Set<String> variables) {}
}

class _Variable extends _Noeud {
  const _Variable(this.nom);

  final String nom;

  @override
  Fraction? evaluer(Fraction? Function(String nom) valeur) => valeur(nom);

  @override
  void collecter(Set<String> variables) => variables.add(nom);
}

class _Oppose extends _Noeud {
  const _Oppose(this.interieur);

  final _Noeud interieur;

  @override
  Fraction? evaluer(Fraction? Function(String nom) valeur) {
    final v = interieur.evaluer(valeur);
    return v == null ? null : -v;
  }

  @override
  void collecter(Set<String> variables) => interieur.collecter(variables);
}

class _Binaire extends _Noeud {
  const _Binaire(this.operateur, this.gauche, this.droite);

  /// « + », « - », « * » ou « / ».
  final String operateur;
  final _Noeud gauche;
  final _Noeud droite;

  @override
  Fraction? evaluer(Fraction? Function(String nom) valeur) {
    final a = gauche.evaluer(valeur);
    final b = droite.evaluer(valeur);
    if (a == null || b == null) return null;
    switch (operateur) {
      case '+':
        return a + b;
      case '-':
        return a - b;
      case '*':
        return a * b;
      default:
        return a / b;
    }
  }

  @override
  void collecter(Set<String> variables) {
    gauche.collecter(variables);
    droite.collecter(variables);
  }
}

class _Appel extends _Noeud {
  const _Appel(this.nom, this.arguments);

  /// « moy », « somme », « min », « max » ou « arrondi ».
  final String nom;
  final List<_Noeud> arguments;

  @override
  Fraction? evaluer(Fraction? Function(String nom) valeur) {
    final valeurs = <Fraction>[];
    for (final a in arguments) {
      final v = a.evaluer(valeur);
      if (v != null) valeurs.add(v);
    }
    if (valeurs.isEmpty) return null;
    if (nom == 'arrondi') {
      final centiemes = (valeurs.first * Fraction(100)).arrondiAuEntier();
      return Fraction(centiemes, 100);
    }
    var somme = Fraction.zero;
    for (final v in valeurs) {
      somme = somme + v;
    }
    switch (nom) {
      case 'somme':
        return somme;
      case 'moy':
        return somme / Fraction(valeurs.length);
      case 'min':
        return _extreme(valeurs, -1);
      default:
        return _extreme(valeurs, 1);
    }
  }

  /// La plus petite ([sens] = -1) ou la plus grande ([sens] = 1) des valeurs.
  static Fraction _extreme(List<Fraction> valeurs, int sens) {
    var retenue = valeurs.first;
    for (final v in valeurs) {
      if (v.compareTo(retenue) * sens > 0) retenue = v;
    }
    return retenue;
  }

  @override
  void collecter(Set<String> variables) {
    for (final a in arguments) {
      a.collecter(variables);
    }
  }
}

// ---------------------------------------------------------------- Analyse

/// Noms de fonctions reconnus (après normalisation) et leur nom officiel.
const Map<String, String> _fonctions = {
  'moy': 'moy',
  'moyenne': 'moy',
  'somme': 'somme',
  'min': 'min',
  'max': 'max',
  'arrondi': 'arrondi',
};

class _Analyseur {
  _Analyseur(this._jetons);

  final List<_Jeton> _jetons;
  var _i = 0;

  _Jeton get _courant => _jetons[_i];

  _Jeton _avancer() {
    final j = _jetons[_i];
    if (_i < _jetons.length - 1) _i++;
    return j;
  }

  _Noeud analyser() {
    final racine = _expression();
    if (_courant.genre != _Genre.fin) throw _inattendu(_courant);
    return racine;
  }

  ErreurFormule _inattendu(_Jeton j) {
    switch (j.genre) {
      case _Genre.fermante:
        return ErreurFormule(
          'Parenthèse fermante « ) » sans parenthèse ouvrante.',
          j.position,
        );
      case _Genre.separateur:
        return ErreurFormule(
          'Le séparateur « ${j.texte} » ne s\'utilise que dans les parenthèses '
          'd\'une fonction (par exemple moy(a; b)).',
          j.position,
        );
      case _Genre.fin:
        return ErreurFormule(
          'La formule est incomplète : une valeur est attendue à la fin.',
          j.position,
        );
      case _Genre.nombre:
      case _Genre.identifiant:
      case _Genre.ouvrante:
        return ErreurFormule(
          'Il manque un opérateur (+, -, *, /) avant « ${j.texte} ».',
          j.position,
        );
      default:
        return ErreurFormule(
          'Une valeur est attendue avant « ${j.texte} ».',
          j.position,
        );
    }
  }

  _Noeud _expression() {
    _Noeud gauche = _terme();
    while (_courant.genre == _Genre.plus || _courant.genre == _Genre.moins) {
      final op = _avancer();
      final droite = _terme();
      gauche = _Binaire(op.genre == _Genre.plus ? '+' : '-', gauche, droite);
    }
    return gauche;
  }

  _Noeud _terme() {
    _Noeud gauche = _unaire();
    while (_courant.genre == _Genre.fois || _courant.genre == _Genre.divise) {
      final op = _avancer();
      final droite = _unaire();
      gauche = _Binaire(op.genre == _Genre.fois ? '*' : '/', gauche, droite);
    }
    return gauche;
  }

  _Noeud _unaire() {
    if (_courant.genre == _Genre.moins) {
      _avancer();
      return _Oppose(_unaire());
    }
    if (_courant.genre == _Genre.plus) {
      _avancer();
      return _unaire();
    }
    return _primaire();
  }

  _Noeud _primaire() {
    final j = _courant;
    if (j.genre == _Genre.nombre) {
      _avancer();
      return _Constante(j.valeur!);
    }
    if (j.genre == _Genre.identifiant) {
      _avancer();
      if (_courant.genre == _Genre.ouvrante) return _appel(j);
      return _Variable(normaliserNom(j.texte));
    }
    if (j.genre == _Genre.ouvrante) {
      _avancer();
      final interieur = _expression();
      if (_courant.genre != _Genre.fermante) {
        throw ErreurFormule(
          'Il manque une parenthèse fermante « ) » pour celle qui s\'ouvre ici.',
          j.position,
        );
      }
      _avancer();
      return interieur;
    }
    if (j.genre == _Genre.fin) {
      throw ErreurFormule(
        'La formule est incomplète : une valeur est attendue à la fin.',
        j.position,
      );
    }
    throw ErreurFormule('Une valeur est attendue avant « ${j.texte} ».', j.position);
  }

  _Noeud _appel(_Jeton nomJeton) {
    final nom = _fonctions[normaliserNom(nomJeton.texte)];
    if (nom == null) {
      throw ErreurFormule(
        'Fonction inconnue : « ${nomJeton.texte} ». Fonctions possibles : moy, '
        'somme, min, max, arrondi.',
        nomJeton.position,
      );
    }
    final ouvrante = _avancer();
    final arguments = <_Noeud>[];
    if (_courant.genre == _Genre.fermante) {
      _avancer();
    } else {
      while (true) {
        arguments.add(_expression());
        if (_courant.genre == _Genre.separateur) {
          _avancer();
          continue;
        }
        if (_courant.genre == _Genre.fermante) {
          _avancer();
          break;
        }
        throw ErreurFormule(
          'Il manque une parenthèse fermante « ) » ou un séparateur « ; » dans '
          '« ${nomJeton.texte}(... ».',
          ouvrante.position,
        );
      }
    }
    if (arguments.isEmpty) {
      throw ErreurFormule(
        'La fonction « ${nomJeton.texte} » attend au moins une valeur.',
        nomJeton.position,
      );
    }
    if (nom == 'arrondi' && arguments.length != 1) {
      throw ErreurFormule(
        'La fonction « arrondi » attend une seule valeur (séparez les valeurs des '
        'autres fonctions par « ; »).',
        nomJeton.position,
      );
    }
    return _Appel(nom, arguments);
  }
}

/// Une formule lue et vérifiée dans sa syntaxe.
class Formule {
  Formule._(this.texte, this._racine);

  /// Texte tel que l'administrateur l'a écrit.
  final String texte;
  final _Noeud _racine;

  static final Map<String, Formule> _memoire = {};

  /// Lit [texte]. [ErreurFormule] si l'écriture est invalide. Le résultat est
  /// gardé en mémoire : relire le même texte ne coûte rien.
  static Formule analyser(String texte) {
    final connue = _memoire[texte];
    if (connue != null) return connue;
    if (texte.trim().isEmpty) throw const ErreurFormule('La formule est vide.');
    final racine = _Analyseur(_lire(texte)).analyser();
    final formule = Formule._(texte, racine);
    if (_memoire.length > 400) _memoire.clear();
    _memoire[texte] = formule;
    return formule;
  }

  /// Lit [texte], ou null s'il est invalide.
  static Formule? essayer(String texte) {
    try {
      return analyser(texte);
    } on ErreurFormule {
      return null;
    }
  }

  /// Noms des variables utilisées (minuscules, sans accent).
  Set<String> get variables {
    final noms = <String>{};
    _racine.collecter(noms);
    return noms;
  }

  /// Calcule la formule. [valeur] donne la valeur d'une variable (null si elle
  /// manque). Retourne null si une valeur manque ; lève [ErreurFormule] pour
  /// une division par zéro ou un nombre trop grand.
  Fraction? evaluer(Fraction? Function(String nom) valeur) => _racine.evaluer(valeur);

  /// Plus petite et plus grande valeur de la formule quand chaque variable prend
  /// l'une des deux bornes de son intervalle.
  ///
  /// [cleDe] associe un nom de variable à la clé de son intervalle (deux noms
  /// peuvent désigner la même valeur, « janvier » et « compo » par exemple).
  /// Pour une formule où chaque valeur n'apparaît qu'une fois, ce sont les
  /// vraies bornes. Null si aucune combinaison ne se calcule (division par zéro).
  Intervalle? bornes({
    required String? Function(String nom) cleDe,
    required Map<String, Intervalle> intervalles,
  }) {
    final cles = <String>{};
    for (final nom in variables) {
      final c = cleDe(nom);
      if (c != null && intervalles.containsKey(c)) cles.add(c);
    }
    final liste = cles.toList()..sort();
    final k = liste.length;
    // Toutes les combinaisons jusqu'à 10 valeurs ; au-delà, tout au minimum et
    // tout au maximum.
    final complet = k <= 10;
    final combinaisons = complet ? (1 << k) : 2;
    Fraction? plusPetite;
    Fraction? plusGrande;
    for (var masque = 0; masque < combinaisons; masque++) {
      final choix = <String, Fraction>{};
      for (var i = 0; i < k; i++) {
        final intervalle = intervalles[liste[i]]!;
        final haut = complet ? ((masque >> i) & 1) == 1 : masque == 1;
        choix[liste[i]] = haut ? intervalle.max : intervalle.min;
      }
      final r = _essayerEvaluer((nom) {
        final c = cleDe(nom);
        return c == null ? null : choix[c];
      });
      if (r == null) continue;
      if (plusPetite == null || r.compareTo(plusPetite) < 0) plusPetite = r;
      if (plusGrande == null || r.compareTo(plusGrande) > 0) plusGrande = r;
    }
    if (plusPetite == null || plusGrande == null) return null;
    return Intervalle(plusPetite, plusGrande);
  }

  Fraction? _essayerEvaluer(Fraction? Function(String nom) valeur) {
    try {
      return evaluer(valeur);
    } on ErreurFormule {
      return null;
    }
  }
}
