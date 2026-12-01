/// Fichiers CSV : écriture (export) et lecture (import).
///
/// Format écrit par GESCO, pensé pour s'ouvrir d'un double-clic dans Excel en
/// français et pour être lu par n'importe quel programme :
///
/// - encodage **UTF-8 avec BOM** (Excel reconnaît ainsi les accents) ;
/// - séparateur **point-virgule** ;
/// - fins de ligne CRLF, première ligne = noms des colonnes ;
/// - un champ qui contient le séparateur, un guillemet ou un retour à la ligne
///   est entouré de guillemets (guillemet doublé à l'intérieur) ;
/// - nombres décimaux avec une **virgule** et deux décimales (convention d'Excel
///   en français avec ce séparateur) ; case vide = pas de valeur, jamais zéro ;
/// - un texte qui commencerait par `=` ou `@` (ou par `+` ou `-` suivi d'autre
///   chose que des chiffres) est précédé d'une apostrophe : Excel ne l'exécute
///   pas comme une formule.
///
/// À la lecture, le séparateur (`;`, tabulation ou `,`) et l'encodage (UTF-8,
/// UTF-16 ou Windows-1252, celui d'Excel en français) sont reconnus.
library;

import 'dart:convert';
import 'dart:typed_data';

import '../data/erreurs.dart';
import 'classeur.dart';
import 'xlsx.dart';

/// Marque d'ordre des octets UTF-8, écrite en tête de chaque fichier.
const List<int> bomUtf8 = [0xEF, 0xBB, 0xBF];

/// Séparateur de colonnes des fichiers écrits par GESCO.
const String separateurCsv = ';';

/// Taille maximale d'un CSV lu (octets) : au-delà, le fichier n'est pas une
/// liste d'élèves ou de notes.
const int tailleMaxCsv = 20 * 1024 * 1024;

final RegExp _formuleInoffensive = RegExp(r'^[+-][0-9 ().\-]*$');

/// Empêche Excel d'interpréter un texte comme une formule : l'apostrophe en tête
/// n'est pas affichée par Excel. Les numéros de téléphone (« +224 620 00 00 00 »)
/// et les nombres négatifs ne sont pas modifiés.
String neutraliserFormule(String texte) {
  if (texte.isEmpty) return texte;
  final c = texte[0];
  if (c == '=' || c == '@' || c == '\t' || c == '\r') return "'$texte";
  if ((c == '+' || c == '-') && !_formuleInoffensive.hasMatch(texte)) return "'$texte";
  return texte;
}

/// Texte d'une valeur de cellule : entier tel quel, décimal à deux décimales
/// avec une virgule, oui/non en 1/0, texte neutralisé.
String texteChampCsv(Object? valeur) {
  if (valeur == null) return '';
  if (valeur is double) return valeur.toStringAsFixed(2).replaceAll('.', ',');
  if (valeur is int) return '$valeur';
  if (valeur is bool) return valeur ? '1' : '0';
  if (valeur is DateTime) {
    String d(int n) => n.toString().padLeft(2, '0');
    return '${valeur.year.toString().padLeft(4, '0')}-${d(valeur.month)}-${d(valeur.day)}';
  }
  return neutraliserFormule(valeur.toString());
}

String _proteger(String champ) {
  if (champ.contains(separateurCsv) ||
      champ.contains('"') ||
      champ.contains('\n') ||
      champ.contains('\r')) {
    return '"${champ.replaceAll('"', '""')}"';
  }
  return champ;
}

/// Texte d'un CSV (sans BOM) : une ligne d'en-têtes puis les lignes de données,
/// séparées par CRLF. Chaque ligne doit avoir autant de valeurs que d'en-têtes.
String ecrireCsv(List<String> entetes, List<List<Object?>> lignes) {
  final sb = StringBuffer();
  sb.write('${entetes.map(_proteger).join(separateurCsv)}\r\n');
  for (final ligne in lignes) {
    if (ligne.length != entetes.length) {
      throw ArgumentError('Une ligne a ${ligne.length} valeurs pour ${entetes.length} colonnes.');
    }
    sb.write('${ligne.map((v) => _proteger(texteChampCsv(v))).join(separateurCsv)}\r\n');
  }
  return sb.toString();
}

/// Octets du fichier : BOM UTF-8 puis le texte de [ecrireCsv].
Uint8List octetsCsv(List<String> entetes, List<List<Object?>> lignes) =>
    Uint8List.fromList([...bomUtf8, ...utf8.encode(ecrireCsv(entetes, lignes))]);

// ------------------------------------------------------------------ Lecture

const List<int> _windows1252 = [
  0x20AC, 0x0081, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021, //
  0x02C6, 0x2030, 0x0160, 0x2039, 0x0152, 0x008D, 0x017D, 0x008F,
  0x0090, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
  0x02DC, 0x2122, 0x0161, 0x203A, 0x0153, 0x009D, 0x017E, 0x0178,
];

String _decoderWindows1252(List<int> octets) => String.fromCharCodes([
      for (final o in octets) o >= 0x80 && o <= 0x9F ? _windows1252[o - 0x80] : o,
    ]);

String _decoderUtf16(Uint8List octets, {required bool petitBoutiste}) {
  final unites = <int>[];
  for (var i = 0; i + 1 < octets.length; i += 2) {
    unites.add(petitBoutiste ? octets[i] | (octets[i + 1] << 8) : (octets[i] << 8) | octets[i + 1]);
  }
  return String.fromCharCodes(unites);
}

/// Texte d'un fichier CSV : UTF-8 (avec ou sans BOM), UTF-16 avec BOM, sinon
/// Windows-1252 (« CSV » enregistré par Excel en français).
String decoderTexteCsv(Uint8List octets) {
  if (octets.length >= 2 && octets[0] == 0xFF && octets[1] == 0xFE) {
    return _decoderUtf16(Uint8List.sublistView(octets, 2), petitBoutiste: true);
  }
  if (octets.length >= 2 && octets[0] == 0xFE && octets[1] == 0xFF) {
    return _decoderUtf16(Uint8List.sublistView(octets, 2), petitBoutiste: false);
  }
  final debut = octets.length >= 3 && octets[0] == 0xEF && octets[1] == 0xBB && octets[2] == 0xBF
      ? 3
      : 0;
  final corps = Uint8List.sublistView(octets, debut);
  try {
    return utf8.decode(corps);
  } on FormatException {
    return _decoderWindows1252(corps);
  }
}

/// Vrai si le contenu ressemble à du texte (pas d'octet de contrôle autre que
/// tabulation et retours à la ligne dans les premiers octets) : un fichier
/// binaire qui n'est pas un classeur Excel n'est pas pris pour un CSV.
bool ressembleATexte(Uint8List octets) {
  if (octets.length >= 2 &&
      ((octets[0] == 0xFF && octets[1] == 0xFE) || (octets[0] == 0xFE && octets[1] == 0xFF))) {
    return true;
  }
  final n = octets.length < 4096 ? octets.length : 4096;
  for (var i = 0; i < n; i++) {
    final o = octets[i];
    if (o < 0x20 && o != 0x09 && o != 0x0A && o != 0x0D) return false;
  }
  return true;
}

/// Séparateur du fichier, d'après la première ligne non vide (hors guillemets) :
/// point-virgule, tabulation ou virgule ; point-virgule par défaut.
String detecterSeparateurCsv(String texte) {
  const candidats = [';', '\t', ','];
  final compte = {for (final c in candidats) c: 0};
  var entreGuillemets = false;
  var contenu = false;
  for (var i = 0; i < texte.length; i++) {
    final c = texte[i];
    if (c == '"') {
      entreGuillemets = !entreGuillemets;
      contenu = true;
    } else if (!entreGuillemets && (c == '\n' || c == '\r')) {
      if (contenu) break;
    } else if (!entreGuillemets && compte.containsKey(c)) {
      compte[c] = compte[c]! + 1;
      contenu = true;
    } else if (c != ' ') {
      contenu = true;
    }
  }
  var meilleur = ';';
  for (final c in candidats) {
    if (compte[c]! > compte[meilleur]!) meilleur = c;
  }
  return meilleur;
}

/// Découpe le texte en lignes de champs (guillemets, séparateur, CRLF, LF ou CR).
List<List<String>> analyserCsv(String texte, String separateur) {
  final lignes = <List<String>>[];
  var ligne = <String>[];
  final champ = StringBuffer();
  var entreGuillemets = false;
  var champEntreGuillemets = false;
  for (var i = 0; i < texte.length; i++) {
    final c = texte[i];
    if (entreGuillemets) {
      if (c == '"') {
        if (i + 1 < texte.length && texte[i + 1] == '"') {
          champ.write('"');
          i++;
        } else {
          entreGuillemets = false;
        }
      } else {
        champ.write(c);
      }
    } else if (c == '"' && champ.isEmpty && !champEntreGuillemets) {
      entreGuillemets = true;
      champEntreGuillemets = true;
    } else if (c == separateur) {
      ligne.add(champ.toString());
      champ.clear();
      champEntreGuillemets = false;
    } else if (c == '\n' || c == '\r') {
      if (c == '\r' && i + 1 < texte.length && texte[i + 1] == '\n') i++;
      ligne.add(champ.toString());
      champ.clear();
      champEntreGuillemets = false;
      lignes.add(ligne);
      ligne = <String>[];
    } else {
      champ.write(c);
    }
  }
  if (entreGuillemets) {
    throw ErreurGesco(
      'Le fichier CSV est mal formé : un guillemet n\'est pas refermé '
      '(à partir de la ligne ${lignes.length + 1}).',
    );
  }
  if (champ.isNotEmpty || ligne.isNotEmpty || champEntreGuillemets) {
    ligne.add(champ.toString());
    lignes.add(ligne);
  }
  return lignes;
}

final RegExp _nombreCsv = RegExp(r'^[+-]?\d+([.,]\d+)?$');

Cellule _cellule(String brut) {
  final t = brut.trim();
  if (t.isEmpty) return const Cellule();
  final nombre = _nombreCsv.hasMatch(t) ? double.tryParse(t.replaceAll(',', '.')) : null;
  return Cellule(texte: t, nombre: nombre);
}

/// Lit un fichier CSV : une feuille nommée [nom], dont chaque ligne du fichier
/// est une ligne (la première ligne du fichier est la ligne 1). Les valeurs sont
/// du texte ; un nombre (avec point ou virgule) a aussi sa valeur numérique. Un
/// texte qui commence par `=` reste du texte : GESCO n'exécute jamais de formule.
FeuilleLue lireCsv(Uint8List octets, {String nom = 'CSV'}) {
  if (octets.isEmpty) throw const ErreurGesco('Le fichier est vide.');
  if (octets.length > tailleMaxCsv) {
    throw const ErreurGesco('Ce fichier CSV est trop volumineux (plus de 20 Mo).');
  }
  final texte = decoderTexteCsv(octets);
  final lignes = analyserCsv(texte, detecterSeparateurCsv(texte));
  return FeuilleLue(nom, [
    for (final l in lignes) [for (final c in l) _cellule(c)],
  ]);
}

/// Lit un fichier de tableur : classeur Excel (.xlsx) ou CSV, reconnu d'après
/// son contenu et non son extension. Un contenu qui n'est ni l'un ni l'autre
/// donne l'erreur de [lireClasseur].
ClasseurLu lireFichierTableur(Uint8List octets, {String nomFeuille = 'CSV'}) {
  if (octets.isEmpty) throw const ErreurGesco('Le fichier est vide.');
  final zip = octets.length >= 4 && octets[0] == 0x50 && octets[1] == 0x4B;
  if (!zip && ressembleATexte(octets)) {
    return ClasseurLu([lireCsv(octets, nom: nomFeuille)]);
  }
  return lireClasseur(octets);
}
