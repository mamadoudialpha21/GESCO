import 'dart:io';

import 'package:flutter/material.dart';

import '../../app/etat_app.dart';
import '../../data/erreurs.dart';
import '../../documents/ouvrir_document.dart';
import '../../import_export/service_export.dart';
import '../commun/composants.dart';
import '../theme.dart';
import 'resultat_fichiers.dart';

/// Échange avec une autre base de données : crée un classeur Excel (et, au
/// choix, un fichier JSON) qui contient tous les élèves, classes, matières,
/// notes, moyennes et méthodes de calcul de l'année, en tables à plat que
/// l'autre base peut importer. Les fichiers sont relus avant d'être annoncés.
class CarteEchange extends StatefulWidget {
  const CarteEchange({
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
  State<CarteEchange> createState() => _CarteEchangeState();
}

class _CarteEchangeState extends State<CarteEchange> {
  bool _json = true;
  bool _matieres = true;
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
      final fichiers = await service.construireEchange(
        anneeId: anneeId,
        avecMoyennesMatieres: _matieres,
        avecJson: _json,
      );
      final dossier = widget.dossier ?? await dossierDocuments();
      final e = await service.enregistrerEchange(fichiers, dossier: dossier);
      _dossierProduit = dossier.path;
      produit = ProduitExcel(
        titre: 'Fichiers créés : ${e.lignesParTable.length} tables, '
            '${e.nbLignes} lignes au total.',
        chemins: [e.classeur.path, if (e.json != null) e.json!.path],
        // Ces fichiers sont faits pour être envoyés, pas pour être lus ici.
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
      key: const Key('carte_echange'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Carte(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.sync_alt, color: CouleursGesco.bleu),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Échange avec une autre base de données',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Crée un fichier à envoyer à une autre base de données en cas de demande '
                'd\'enregistrement : élèves, classes, matières, notes mois par mois, '
                'moyennes et rangs (mois, périodes, année) et méthode de calcul de chaque '
                'cycle, pour toute l\'année scolaire. Chaque feuille est une table à plat '
                'dont la première ligne donne les noms des colonnes ; la feuille LISEZ-MOI '
                'explique chaque colonne.',
                key: Key('echange_description'),
                style: TextStyle(color: CouleursGesco.gris),
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                key: const Key('echange_json'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _json,
                onChanged: _enCours ? null : (v) => setState(() => _json = v ?? true),
                title: const Text('Créer aussi un fichier JSON'),
                subtitle: const Text(
                  'Même contenu que le classeur, dans un format qu\'un programme lit directement.',
                ),
              ),
              CheckboxListTile(
                key: const Key('echange_matieres'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _matieres,
                onChanged: _enCours ? null : (v) => setState(() => _matieres = v ?? true),
                title: const Text('Inclure la note de chaque matière pour chaque période'),
                subtitle: const Text(
                  'Rend les fichiers plus volumineux ; décochez si seules les moyennes '
                  'générales sont utiles.',
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.icon(
                  key: const Key('echange_creer'),
                  onPressed: _enCours ? null : _creer,
                  icon: _enCours
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.ios_share),
                  label: Text(_enCours ? 'Création en cours...' : 'Créer les fichiers d\'échange'),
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
            prefixe: 'echange',
          ),
        ],
      ],
    );
  }
}
