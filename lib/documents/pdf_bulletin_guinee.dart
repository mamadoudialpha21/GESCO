/// Bulletin « Modèle Guinée » : A4 portrait, une page par élève.
///
/// La mise en page reproduit le modèle `docs/modele_bulletin_mensuel.jpg` :
/// en-tête (ministère, IRE, DEP/DCE, République de Guinée), bandeau de
/// l'établissement (drapeau, nom, devise, logo), barre grise, titre souligné,
/// bloc élève, tableau à en-tête de couleur, moyenne générale, rang,
/// appréciation, mention, date, parent ou tuteur, cachet et signature.
///
/// Rien n'est écrit en dur : ministère, IRE, DEP/DCE, ville, drapeau, titre du
/// signataire et couleur du tableau viennent de la fiche de l'établissement.
/// Les bulletins de composition, de semestre et annuel gardent la même
/// identité ; seuls le titre et les colonnes du tableau changent.
///
/// Une page par élève est garantie : si le contenu dépasse la page (très
/// nombreuses matières, appréciations très longues), il est réduit pour y
/// tenir au lieu de continuer sur une seconde page.
library;

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../domain/arrondi.dart';
import '../domain/calendrier.dart' show MethodeCalcul;
import 'elements_pdf.dart';
import 'modele_bulletin.dart';
import 'polices_pdf.dart';
import 'styles_bulletin.dart';

const _grisBarre = PdfColor.fromInt(0xFF595959);
const _grisTitre = PdfColor.fromInt(0xFF7A7A7A);
const _grisTexte = PdfColor.fromInt(0xFF404040);
const _grisTotaux = PdfColor.fromInt(0xFFA6A6A6);
const _grisRecap = PdfColor.fromInt(0xFFE3E3E3);
const _noir = PdfColor.fromInt(0xFF000000);

/// Jaune du drapeau, assombri pour rester lisible une fois imprimé.
const _jauneLisible = PdfColor.fromInt(0xFFC79A00);

/// Couleur du tableau lue dans la fiche de l'établissement (#RRGGBB) ; la
/// couleur d'origine si l'écriture n'est pas valide.
PdfColor couleurTableauGuinee(String texte) {
  final m = RegExp(r'^#([0-9A-Fa-f]{6})$').firstMatch(texte.trim());
  final valeur = int.parse(m?.group(1) ?? 'C2258F', radix: 16);
  return PdfColor.fromInt(0xFF000000 | valeur);
}

/// Texte lisible sur [fond] : blanc sur une couleur foncée, noir sur une claire.
PdfColor texteSur(PdfColor fond) {
  final luminance = 0.2126 * fond.red + 0.7152 * fond.green + 0.0722 * fond.blue;
  return luminance > 0.62 ? _noir : PdfColors.white;
}

/// Coefficient réellement appliqué à une matière : celui du programme, ou 1
/// quand la moyenne simple est choisie (les coefficients sont alors ignorés).
int coefficientEffectif(Bulletin b, LigneBulletin l) => b.ponderee ? l.coefficient : 100;

/// Ligne TOTAUX du tableau : somme des coefficients et total des points
/// (Σ note × coefficient, en centièmes) des matières qui comptent dans la
/// moyenne, c'est-à-dire ni facultatives ni sans note. Une note absente,
/// dispensée ou non saisie n'est jamais comptée comme zéro.
({int coefficients, int points}) totauxGuinee(Bulletin b) {
  var coefficients = 0;
  var produits = 0;
  for (final l in b.lignes) {
    final n = l.note;
    if (l.facultative || n == null) continue;
    final c = coefficientEffectif(b, l);
    coefficients += c;
    produits += n * c;
  }
  return (coefficients: coefficients, points: divisionArrondie(produits, 100));
}

/// Texte de la note de bas de tableau quand un coefficient a changé pendant la
/// période couverte par le bulletin.
const String noteCoefficientVarie =
    '* Le coefficient de cette matière a changé en cours de période : chaque mois a été '
    'calculé avec le coefficient en vigueur ce mois-là ; le coefficient affiché est celui '
    'du dernier mois noté.';

/// Vrai si une matière comptée dans la moyenne a changé de coefficient pendant
/// la période du bulletin. Le total des points (Σ note × coefficient) n'a alors
/// plus de sens (la note de la période mélange plusieurs coefficients) : il
/// n'est pas imprimé, pour ne jamais afficher un chiffre faux.
bool coefficientsVarient(Bulletin b) =>
    b.ponderee && b.lignes.any((l) => !l.facultative && l.coefficientVarie);

/// Produit le PDF des bulletins « Modèle Guinée » : une page A4 par bulletin.
Future<DocumentPdf> genererBulletinsGuinee(
  List<Bulletin> bulletins, {
  required StyleBulletin style,
  required PolicesPdf polices,
}) async {
  if (bulletins.isEmpty) {
    throw ArgumentError('Aucun bulletin à imprimer.');
  }
  final premier = bulletins.first;
  final outils = OutilsPdf(style: style, polices: polices);
  final doc = pw.Document(
    title: bulletins.length == 1
        ? '${premier.titreGuinee} - ${premier.nomComplet}'
        : '${premier.titreGuinee} - ${premier.classeNom}',
    author: premier.etablissementNom,
    creator: 'GESCO',
    subject: 'Année scolaire ${premier.anneeLibelle}',
  );
  for (final b in bulletins) {
    doc.addPage(_PageGuinee(b, outils).construire());
  }
  final octets = await doc.save();
  return DocumentPdf(octets: octets, pages: doc.document.pdfPageList.pages.length);
}

/// Taille du texte et espacement du tableau selon le nombre de matières.
class _Densite {
  const _Densite(this.police, this.rembourrage);

  factory _Densite.pour(int nbLignes) {
    if (nbLignes <= 10) return const _Densite(10, 4.6);
    if (nbLignes <= 14) return const _Densite(9.5, 3.6);
    if (nbLignes <= 18) return const _Densite(9, 2.8);
    if (nbLignes <= 24) return const _Densite(8.5, 2.0);
    return const _Densite(8, 1.4);
  }

  final double police;
  final double rembourrage;
}

class _PageGuinee {
  _PageGuinee(this.b, this.o)
      : d = _Densite.pour(b.lignes.length),
        couleur = couleurTableauGuinee(b.couleurTableau);

  final Bulletin b;
  final OutilsPdf o;
  final _Densite d;
  final PdfColor couleur;

  static final double _largeur = PdfPageFormat.a4.width - 64;

  bool get _avecDetail => b.colonnes.isNotEmpty;

  pw.TextStyle _st(double taille,
          {bool gras = false, bool italique = false, PdfColor? couleur}) =>
      o.st(taille, gras: gras, italique: italique, couleur: couleur ?? _noir);

  pw.Page construire() {
    return pw.Page(
      pageTheme: pw.PageTheme(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(32, 26, 32, 22),
        theme: o.theme,
      ),
      build: (context) => pw.Align(
        alignment: pw.Alignment.topCenter,
        child: pw.FittedBox(
          fit: pw.BoxFit.scaleDown,
          alignment: pw.Alignment.topCenter,
          child: pw.SizedBox(
            width: _largeur,
            child: pw.Column(
              mainAxisSize: pw.MainAxisSize.min,
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                _entete(),
                pw.SizedBox(height: 8),
                _bandeau(),
                pw.SizedBox(height: 8),
                pw.Container(height: 8, color: _grisBarre),
                pw.SizedBox(height: d.rembourrage + 8),
                pw.Center(
                  child: pw.Text(
                    b.titreGuinee,
                    style: _st(16).copyWith(decoration: pw.TextDecoration.underline),
                  ),
                ),
                pw.SizedBox(height: d.rembourrage + 8),
                _eleve(),
                pw.SizedBox(height: d.rembourrage + 6),
                _tableau(),
                pw.SizedBox(height: d.rembourrage + 5),
                _synthese(),
                pw.SizedBox(height: 8),
                _pied(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // --------------------------------------------------------------- En-tête

  pw.Widget _entete() {
    final gauche = [
      if (b.ministere.trim().isNotEmpty) b.ministere.trim(),
      if (b.ire.trim().isNotEmpty) 'IRE : ${b.ire.trim()}',
      if (b.depDce.trim().isNotEmpty) 'DEP/DCE : ${b.depDce.trim()}',
    ];
    pw.TextSpan mot(String texte, PdfColor c) =>
        pw.TextSpan(text: texte, style: _st(12.5, couleur: c));
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Expanded(
          flex: 3,
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              for (final ligne in gauche)
                pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 3),
                  child: pw.Text(ligne, style: _st(8.5, gras: true, couleur: _grisTexte)),
                ),
            ],
          ),
        ),
        pw.Expanded(
          flex: 6,
          child: pw.Column(
            children: [
              pw.Text('RÉPUBLIQUE DE GUINÉE', style: _st(16, couleur: _grisTitre)),
              pw.SizedBox(height: 2),
              pw.RichText(
                text: pw.TextSpan(
                  children: [
                    mot('Travail', rougeGuinee),
                    mot('-', _grisTitre),
                    mot('Justice', _jauneLisible),
                    mot('-', _grisTitre),
                    mot('Solidarité', vertGuinee),
                  ],
                ),
              ),
              pw.SizedBox(height: 4),
              pw.Container(width: 150, height: 0.7, color: _grisTitre),
            ],
          ),
        ),
        pw.Expanded(flex: 3, child: pw.SizedBox()),
      ],
    );
  }

  pw.Widget _drapeauGuinee() => pw.Row(
        children: [
          for (final c in [rougeGuinee, jauneGuinee, vertGuinee])
            pw.Expanded(child: pw.Container(color: c)),
        ],
      );

  /// Taille du nom de l'établissement : réduite pour les noms longs afin qu'ils
  /// restent sur une seule ligne entre le drapeau et le logo.
  double _taillePoliceNom(int longueur) {
    if (longueur <= 30) return 13.5;
    if (longueur <= 40) return 12;
    if (longueur <= 50) return 10.5;
    return 9.5;
  }

  pw.Widget _bandeau() {
    final drapeau = o.image(b.drapeau);
    final logo = o.image(b.logo);
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        pw.SizedBox(
          width: 74,
          height: 46,
          child: drapeau != null
              ? pw.Image(drapeau, fit: pw.BoxFit.contain, alignment: pw.Alignment.centerLeft)
              : _drapeauGuinee(),
        ),
        pw.Expanded(
          child: pw.Padding(
            padding: const pw.EdgeInsets.symmetric(horizontal: 8),
            child: pw.Column(
              mainAxisSize: pw.MainAxisSize.min,
              children: [
                if (b.etablissementNom.trim().isNotEmpty)
                  pw.Text(
                    b.etablissementNom.trim().toUpperCase(),
                    style: _st(_taillePoliceNom(b.etablissementNom.trim().length),
                        gras: true, couleur: _grisTexte),
                    textAlign: pw.TextAlign.center,
                  ),
                if (b.devise.trim().isNotEmpty) ...[
                  pw.SizedBox(height: 3),
                  pw.Text(
                    b.devise.trim(),
                    style: _st(10, gras: true, couleur: _grisTitre),
                    textAlign: pw.TextAlign.center,
                  ),
                ],
              ],
            ),
          ),
        ),
        pw.SizedBox(
          width: 74,
          height: 54,
          child: logo == null
              ? null
              : pw.Image(logo, fit: pw.BoxFit.contain, alignment: pw.Alignment.centerRight),
        ),
      ],
    );
  }

  // ------------------------------------------------------------ Bloc élève

  pw.Widget _silhouette() {
    const fond = PdfColor.fromInt(0xFFD3D3D3);
    return pw.Container(
      width: 54,
      height: 54,
      decoration: pw.BoxDecoration(color: fond, shape: pw.BoxShape.circle),
      child: pw.Stack(
        children: [
          pw.Positioned(
            left: 18,
            top: 11,
            child: pw.Container(
              width: 18,
              height: 18,
              decoration: pw.BoxDecoration(
                color: PdfColors.white,
                shape: pw.BoxShape.circle,
              ),
            ),
          ),
          pw.Positioned(
            left: 11,
            bottom: 7,
            child: pw.Container(
              width: 32,
              height: 16,
              decoration: pw.BoxDecoration(
                color: PdfColors.white,
                borderRadius: pw.BorderRadius.only(
                  topLeft: pw.Radius.circular(16),
                  topRight: pw.Radius.circular(16),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget _photo() {
    final photo = o.image(b.photo);
    if (photo == null) return pw.SizedBox(width: 56, height: 56, child: _silhouette());
    return pw.Container(
      width: 56,
      height: 66,
      decoration: pw.BoxDecoration(border: pw.Border.all(color: _grisTitre, width: 0.5)),
      child: pw.Image(photo, fit: pw.BoxFit.contain),
    );
  }

  pw.Widget _info(String etiquette, String valeur) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 3.5),
      child: pw.RichText(
        text: pw.TextSpan(
          children: [
            pw.TextSpan(text: '$etiquette : ', style: _st(10.5)),
            pw.TextSpan(text: valeur, style: _st(10.5, gras: true)),
          ],
        ),
      ),
    );
  }

  /// « 05/03/2011 à Conakry », « 05/03/2011 », « à Conakry » ou vide.
  String get _naissance {
    final date = b.dateNaissance;
    final texteDate = (date != null && date.length == 10)
        ? '${date.substring(8, 10)}/${date.substring(5, 7)}/${date.substring(0, 4)}'
        : '';
    final lieu = b.lieuNaissance.trim();
    if (lieu.isEmpty) return texteDate;
    return texteDate.isEmpty ? 'à $lieu' : '$texteDate à $lieu';
  }

  pw.Widget _eleve() {
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        _photo(),
        pw.SizedBox(width: 14),
        pw.Expanded(
          flex: 5,
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              _info('Matricule', b.matricule),
              _info('Nom', b.eleveNom.toUpperCase()),
              _info('Prénom', b.elevePrenom),
              _info('Né(e) le', _naissance),
            ],
          ),
        ),
        pw.Expanded(
          flex: 4,
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              _info('Évaluation', b.periodeLibelle),
              _info('Année Scolaire', b.anneeLibelle),
              _info('Classe', b.classeNom),
            ],
          ),
        ),
      ],
    );
  }

  // --------------------------------------------------------------- Tableau

  pw.Widget _cellule(
    String texte, {
    required pw.TextStyle style,
    bool aGauche = false,
    double? rembourrage,
  }) {
    return pw.Container(
      alignment: aGauche ? pw.Alignment.centerLeft : pw.Alignment.center,
      padding: pw.EdgeInsets.symmetric(horizontal: 2.5, vertical: rembourrage ?? d.rembourrage),
      child: pw.Text(
        texte,
        style: style,
        textAlign: aGauche ? pw.TextAlign.left : pw.TextAlign.center,
      ),
    );
  }

  int _coef(LigneBulletin l) => coefficientEffectif(b, l);

  String _texteNote(int? note, String statut) =>
      note != null ? formaterCentiemes(note) : statut;

  String _texteCoef(LigneBulletin l) => l.facultative
      ? '—'
      : '${formaterCoefficient(_coef(l))}${b.ponderee && l.coefficientVarie ? '*' : ''}';

  pw.Widget _tableau() {
    if (b.lignes.isEmpty) {
      return pw.Text(
        'Aucune matière n\'est enregistrée pour cette classe.',
        style: _st(10, italique: true, couleur: _grisTexte),
      );
    }
    final tableau = _avecDetail ? _tableauDetail() : _tableauSimple();
    if (!coefficientsVarient(b)) return tableau;
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        tableau,
        pw.SizedBox(height: 3),
        pw.Text(noteCoefficientVarie, style: _st(7, italique: true, couleur: _grisTexte)),
      ],
    );
  }

  pw.TableBorder get _bordure => pw.TableBorder.all(color: _noir, width: 0.7);

  pw.TableRow _enteteTableau(List<String> titres, {required double taille, Set<int> aGauche = const {}}) {
    final texte = texteSur(couleur);
    return pw.TableRow(
      decoration: pw.BoxDecoration(color: couleur),
      children: [
        for (var i = 0; i < titres.length; i++)
          _cellule(
            titres[i],
            style: _st(taille, gras: true, couleur: texte),
            aGauche: aGauche.contains(i),
            rembourrage: 4,
          ),
      ],
    );
  }

  /// Tableau du bulletin mensuel et du bulletin de composition :
  /// N | MATIÈRES | COEFFICIENT | NOTES | APPRÉCIATION.
  pw.Widget _tableauSimple() {
    final corps = _st(d.police);
    final gras = _st(d.police, gras: true);
    final totaux = totauxGuinee(b);
    return pw.Table(
      border: _bordure,
      defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
      columnWidths: const {
        0: pw.FixedColumnWidth(50),
        1: pw.FlexColumnWidth(3.4),
        2: pw.FixedColumnWidth(80),
        3: pw.FixedColumnWidth(52),
        4: pw.FlexColumnWidth(2.2),
      },
      children: [
        _enteteTableau(
          const ['N', 'MATIÈRES', 'COEFFICIENT', 'NOTES', 'APPRÉCIATION'],
          taille: 8.5,
        ),
        for (var i = 0; i < b.lignes.length; i++)
          pw.TableRow(
            children: [
              _cellule('${i + 1}', style: corps),
              _cellule(
                b.lignes[i].facultative
                    ? '${b.lignes[i].matiere} (facultative)'
                    : b.lignes[i].matiere,
                style: gras,
                aGauche: true,
              ),
              _cellule(_texteCoef(b.lignes[i]), style: corps),
              _cellule(_texteNote(b.lignes[i].note, b.lignes[i].statut), style: gras),
              _cellule(
                b.lignes[i].appreciation,
                style: _st(d.police - 1),
                aGauche: true,
              ),
            ],
          ),
        pw.TableRow(
          decoration: pw.BoxDecoration(color: _grisTotaux),
          children: [
            _cellule('TOTAUX', style: _st(d.police - 0.5, gras: true)),
            _cellule('', style: corps),
            _cellule(
              totaux.coefficients == 0 ? '' : formaterCoefficient(totaux.coefficients),
              style: gras,
            ),
            _cellule(
              totaux.coefficients == 0 || coefficientsVarient(b)
                  ? ''
                  : formaterCentiemes(totaux.points),
              style: gras,
            ),
            _cellule('', style: corps),
          ],
        ),
      ],
    );
  }

  /// Tableau du bulletin de semestre et du bulletin annuel :
  /// N | MATIÈRES | COEF. | une colonne par mois ou par période | moyenne |
  /// APPRÉCIATION, puis les lignes TOTAUX, MOYENNE et RANG.
  /// Titre d'une colonne de détail en majuscules : la précision entre
  /// parenthèses passe à la ligne (« COMPO 1\n(JANV.) »).
  static String _titreColonne(String titre) {
    final t = titre.toUpperCase();
    final i = t.indexOf('(');
    return i > 0 ? '${t.substring(0, i).trim()}\n${t.substring(i)}' : t;
  }

  pw.Widget _tableauDetail() {
    final n = b.colonnes.length;
    final taille = d.police - 1.5;
    final corps = _st(taille);
    final gras = _st(taille, gras: true);
    final totaux = totauxGuinee(b);
    final numero = b.numeroPeriode;
    final String titreMoyenne;
    if (b.type == TypeBulletin.annuel) {
      titreMoyenne = 'MOY.\nANNUELLE';
    } else if (b.methode == MethodeCalcul.semestresCompo && numero != null) {
      titreMoyenne = 'MOY.\nSEMESTRE $numero';
    } else {
      titreMoyenne = 'MOY.\n${b.periodeLibelle.toUpperCase()}';
    }
    // Titres des colonnes sur deux lignes (« COMPO 1 » puis « (DÉCEMBRE) ») et
    // largeur qui laisse chaque ligne entière : un mot ne doit jamais être
    // coupé au milieu (« SEMESTR / E 1 »).
    final titresColonnes = [for (final c in b.colonnes) _titreColonne(c.titre)];
    var besoin = 0.0;
    for (final t in titresColonnes) {
      for (final ligne in t.split('\n')) {
        final largeur = ligne.length * 5.6 + 8;
        if (largeur > besoin) besoin = largeur;
      }
    }
    final base = n <= 3 ? 44.0 : (n == 4 ? 38.0 : 35.0);
    final plafond = n <= 3 ? 70.0 : (n == 4 ? 56.0 : 46.0);
    final largeurColonne = besoin > plafond ? plafond : (besoin > base ? besoin : base);

    List<pw.Widget> ligneRecap(String titre, String Function(int?, int?) texte, {int? moyenne, int? rang}) => [
          _cellule('', style: corps),
          _cellule(titre, style: gras, aGauche: true),
          _cellule('', style: corps),
          for (final c in b.colonnes) _cellule(texte(c.moyenne, c.rang), style: gras),
          _cellule(texte(moyenne, rang), style: gras),
          _cellule('', style: corps),
        ];

    return pw.Table(
      border: _bordure,
      defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
      columnWidths: {
        0: const pw.FixedColumnWidth(20),
        1: const pw.FlexColumnWidth(3),
        2: const pw.FixedColumnWidth(30),
        for (var i = 0; i < n; i++) 3 + i: pw.FixedColumnWidth(largeurColonne),
        3 + n: const pw.FixedColumnWidth(58),
        4 + n: const pw.FlexColumnWidth(2),
      },
      children: [
        _enteteTableau(
          [
            'N',
            'MATIÈRES',
            'COEF.',
            ...titresColonnes,
            titreMoyenne,
            'APPRÉCIATION',
          ],
          taille: 7,
          aGauche: const {},
        ),
        for (var i = 0; i < b.lignes.length; i++)
          pw.TableRow(
            children: [
              _cellule('${i + 1}', style: corps),
              _cellule(
                b.lignes[i].facultative
                    ? '${b.lignes[i].matiere} (facultative)'
                    : b.lignes[i].matiere,
                style: gras,
                aGauche: true,
              ),
              _cellule(_texteCoef(b.lignes[i]), style: corps),
              for (var k = 0; k < n; k++)
                _cellule(
                  k < b.lignes[i].detail.length
                      ? _texteNote(b.lignes[i].detail[k].note, b.lignes[i].detail[k].statut)
                      : '',
                  style: corps,
                ),
              _cellule(_texteNote(b.lignes[i].note, b.lignes[i].statut), style: gras),
              _cellule(b.lignes[i].appreciation, style: _st(taille - 0.5), aGauche: true),
            ],
          ),
        pw.TableRow(
          decoration: pw.BoxDecoration(color: _grisTotaux),
          children: [
            _cellule('', style: corps),
            _cellule('TOTAUX', style: gras, aGauche: true),
            _cellule(
              totaux.coefficients == 0 ? '' : formaterCoefficient(totaux.coefficients),
              style: gras,
            ),
            for (var k = 0; k < n; k++) _cellule('', style: corps),
            _cellule(
              totaux.coefficients == 0 || coefficientsVarient(b)
                  ? ''
                  : formaterCentiemes(totaux.points),
              style: gras,
            ),
            _cellule('', style: corps),
          ],
        ),
        pw.TableRow(
          decoration: pw.BoxDecoration(color: _grisRecap),
          children: ligneRecap(
            'MOYENNE',
            (moyenne, _) => moyenne == null ? '' : formaterCentiemes(moyenne),
            moyenne: b.moyenne,
          ),
        ),
        pw.TableRow(
          decoration: pw.BoxDecoration(color: _grisRecap),
          children: ligneRecap(
            'RANG',
            (_, rang) => rang == null ? '' : formaterRang(rang),
            rang: b.rang,
          ),
        ),
      ],
    );
  }

  // -------------------------------------------------------------- Synthèse

  pw.Widget _champ(String etiquette, String valeur, {double taille = 10.5}) {
    return pw.RichText(
      text: pw.TextSpan(
        children: [
          pw.TextSpan(text: etiquette, style: _st(taille)),
          pw.TextSpan(text: valeur.isEmpty ? '' : ' $valeur', style: _st(taille, gras: true)),
        ],
      ),
    );
  }

  String get _texteRang {
    final r = b.rang;
    if (r == null) return '';
    return '${formaterRang(r)}${b.exAequo ? ' ex æquo' : ''} / ${b.effectif}';
  }

  pw.Widget _synthese() {
    final moyenne = b.moyenneImprimee;
    final decision = b.decisionConseil.trim().isNotEmpty ? b.decisionConseil.trim() : b.decision.trim();
    final espace = pw.SizedBox(height: d.rembourrage + 4);
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(flex: 11, child: _champ('MOYENNE GENERALE :', moyenne)),
            pw.Expanded(flex: 9, child: _champ('RANG :', _texteRang)),
          ],
        ),
        espace,
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              flex: 11,
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text('APPRECIATION', style: _st(10.5)),
                  if (b.appreciation.trim().isNotEmpty) ...[
                    pw.SizedBox(height: 2),
                    pw.Text(b.appreciation.trim(), style: _st(9.5, gras: true)),
                  ],
                ],
              ),
            ),
            pw.Expanded(flex: 9, child: _champ('MENTION :', b.mention.trim())),
          ],
        ),
        if (b.type == TypeBulletin.annuel) ...[
          espace,
          _champ('DÉCISION DU CONSEIL DE CLASSE :', decision),
        ],
        if (b.horsEchelle) ...[
          pw.SizedBox(height: 4),
          pw.Text(
            Bulletin.noteHorsEchelle,
            style: _st(8, italique: true, couleur: _grisTexte),
          ),
        ],
        if (b.incomplet && b.moyenne != null) ...[
          pw.SizedBox(height: 4),
          pw.Text(
            'Résultat provisoire : certaines notes ne sont pas saisies, '
            'la moyenne porte sur les notes disponibles.',
            style: _st(8, italique: true, couleur: _grisTexte),
          ),
        ],
        if (b.moyenne == null) ...[
          pw.SizedBox(height: 4),
          pw.Text(
            'Aucune note chiffrée : la moyenne et le rang ne peuvent pas être calculés.',
            style: _st(8, italique: true, couleur: _grisTexte),
          ),
        ],
      ],
    );
  }

  // ------------------------------------------------------------------ Pied

  pw.Widget _pied() {
    final date = dateFrancaise(b.dateEdition ?? DateTime.now());
    final ville = b.ville.trim().toUpperCase();
    final ligneDate = ville.isEmpty ? 'Le $date' : '$ville, le $date';
    final cachet = o.image(b.cachet);
    final signature = o.image(b.signature);
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Padding(
          padding: const pw.EdgeInsets.only(right: 24),
          child: pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Text(ligneDate, style: _st(10.5, italique: true)),
          ),
        ),
        pw.SizedBox(height: 8),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              child: pw.Center(
                child: pw.Text('PARENT/TUTEUR(RICE)', style: _st(10)),
              ),
            ),
            pw.Expanded(
              child: pw.Column(
                children: [
                  pw.Text(b.titreSignataire.trim(), style: _st(10, gras: true)),
                  pw.SizedBox(
                    width: 190,
                    height: 66,
                    child: pw.Stack(
                      children: [
                        if (cachet != null)
                          pw.Align(
                            alignment: pw.Alignment.centerLeft,
                            child: pw.Image(cachet, height: 62),
                          ),
                        if (signature != null)
                          pw.Align(
                            alignment: pw.Alignment.centerRight,
                            child: pw.Image(signature, height: 46),
                          ),
                      ],
                    ),
                  ),
                  if (b.directeur.trim().isNotEmpty)
                    pw.Text(b.directeur.trim(), style: _st(10, gras: true)),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}
