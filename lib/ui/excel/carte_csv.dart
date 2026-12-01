import 'dart:io';

import 'package:flutter/material.dart';

import '../../app/etat_app.dart';
import '../../data/erreurs.dart';
import '../../documents/ouvrir_document.dart';
import '../../import_export/export_csv.dart';
import '../../import_export/service_export.dart';
import '../commun/choix.dart';
import '../commun/composants.dart';
import '../theme.dart';
import 'resultat_fichiers.dart';

/// Export CSV : élèves, classes, matières et coefficients, notes, moyennes,
/// classements, résultats annuels ou année complète. Les colonnes sont celles de
/// l'échange avec une autre base de données ; les fichiers (UTF-8 avec BOM,
/// séparateur « ; ») s'ouvrent dans Excel et sont relus avant d'être annoncés.
class CarteCsv extends StatefulWidget {
  const CarteCsv({
    super.key,
    required this.etat,
    required this.ouvreur,
    this.dossier,
    this.maintenant,
  });

  final EtatApp etat;
  final Ouvreur ouvreur;
  final Directory? dossier;
  final DateTime Function()? maintenant;

  @override
  State<CarteCsv> createState() => _CarteCsvState();
}

class _CarteCsvState extends State<CarteCsv> {
  TypeCsv _type = TypeCsv.eleves;
  bool _enCours = false;
  ProduitExcel? _produit;
  String _dossierProduit = '';

  Future<void> _creer() async {
    final anneeId = widget.etat.anneeId;
    if (_enCours || anneeId == null) return;
    setState(() => _enCours = true);
    ProduitExcel? produit;
    String? erreur;
    try {
      final service = ServiceExport(widget.etat.services, maintenant: widget.maintenant);
      final fichiers = await service.construireCsv(_type, anneeId: anneeId);
      final dossier = widget.dossier ?? await dossierDocuments();
      final e = await service.enregistrerCsv(fichiers, dossier: dossier);
      _dossierProduit = (e.dossier ?? dossier).path;
      final n = e.fichiers.length;
      produit = ProduitExcel(
        titre: n == 1
            ? 'Fichier CSV créé : ${_type.libelle}, ${e.nbLignes} ligne${e.nbLignes > 1 ? 's' : ''}.'
            : 'Dossier créé : $n fichiers CSV, ${e.nbLignes} lignes au total.',
        chemins: [for (final f in e.fichiers) f.path],
        // Ces fichiers sont faits pour être envoyés ou importés ailleurs.
        ouvert: true,
      );
    } on ErreurGesco catch (e) {
      erreur = e.message;
    } catch (e) {
      erreur = 'Erreur inattendue : $e';
    }
    if (!mounted) return;
    setState(() {
      _enCours = false;
      _produit = produit ?? _produit;
    });
    if (erreur != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(erreur), backgroundColor: CouleursGesco.rouge),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const Key('carte_csv'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Carte(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.description_outlined, color: CouleursGesco.bleu),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text('Export CSV', style: Theme.of(context).textTheme.titleMedium),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Crée des fichiers CSV (texte avec des colonnes séparées par des points-virgules), '
                'à ouvrir dans Excel ou à envoyer à un autre programme. Un fichier = une table, '
                'avec les colonnes de l\'échange avec une autre base de données ; l\'élève se '
                'reconnaît à son matricule. Les nombres décimaux s\'écrivent avec une virgule.',
                key: Key('csv_description'),
                style: TextStyle(color: CouleursGesco.gris),
              ),
              const SizedBox(height: 12),
              ChoixListe<TypeCsv>(
                cleChamp: const Key('csv_type'),
                libelle: 'Que voulez-vous exporter ?',
                valeur: _type,
                options: [for (final t in TypeCsv.values) (t, t.libelle)],
                onChanged: (v) {
                  if (v != null) setState(() => _type = v);
                },
              ),
              const SizedBox(height: 8),
              Text(
                _type.description,
                key: const Key('csv_type_description'),
                style: const TextStyle(color: CouleursGesco.gris),
              ),
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.icon(
                  key: const Key('csv_creer'),
                  onPressed: _enCours ? null : _creer,
                  icon: _enCours
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.file_download_outlined),
                  label: Text(_enCours ? 'Création en cours...' : 'Créer le fichier CSV'),
                ),
              ),
            ],
          ),
        ),
        if (_produit != null) ...[
          const SizedBox(height: 16),
          CarteProduit(
            produit: _produit!,
            ouvrir: widget.ouvreur,
            dossier: _dossierProduit,
            prefixe: 'csv',
          ),
        ],
      ],
    );
  }
}
