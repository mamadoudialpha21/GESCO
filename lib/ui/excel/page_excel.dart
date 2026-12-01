import 'dart:io';

import 'package:flutter/material.dart';

import '../../app/etat_app.dart';
import '../../documents/ouvrir_document.dart';
import '../../domain/permissions.dart';
import '../commun/chargeur.dart';
import '../commun/composants.dart';
import 'carte_csv.dart';
import 'carte_echange.dart';
import 'donnees_excel.dart';
import 'vue_exports.dart';
import 'vue_import_eleves.dart';
import 'vue_import_notes.dart';
import 'vue_listes_vierges.dart';

enum _Vue { exporter, listes, importEleves, importNotes }

/// Fichiers Excel : exports des données, listes de notes vierges pour les
/// enseignants, import des élèves et import des notes.
class PageExcel extends StatefulWidget {
  const PageExcel({
    super.key,
    required this.etat,
    required this.allerAuxParametres,
    this.ouvreur = ouvrirFichier,
    this.dossier,
    this.maintenant,
    this.selecteur,
  });

  final EtatApp etat;
  final VoidCallback allerAuxParametres;

  /// Ouvre un fichier ou un dossier dans le programme du système.
  final Ouvreur ouvreur;

  /// Dossier d'enregistrement ; « Documents\GESCO » si absent (tests).
  final Directory? dossier;

  /// Horloge (remplaçable dans les tests).
  final DateTime Function()? maintenant;

  /// Choix du fichier à importer (remplaçable dans les tests, qui l'utilisent
  /// pour les deux imports). Sans lui : Excel ou CSV pour les élèves, Excel
  /// seulement pour les notes.
  final SelecteurFichier? selecteur;

  @override
  State<PageExcel> createState() => _PageExcelState();
}

class _PageExcelState extends State<PageExcel> {
  _Vue _vue = _Vue.exporter;

  @override
  Widget build(BuildContext context) {
    final etat = widget.etat;
    if (!etat.peut(Permission.importExport)) {
      return const MessageVide(
        'Votre compte n\'a pas le droit d\'importer ou d\'exporter des fichiers Excel.',
        icone: Icons.lock_outline,
      );
    }
    return Chargeur<DonneesExcel>(
      cle: (etat.anneeId, etat.version),
      charger: () => DonneesExcel.charger(etat),
      builder: _contenu,
    );
  }

  Widget _sansDonnees(String message, IconData icone) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          MessageVide(message, icone: icone),
          FilledButton.icon(
            onPressed: widget.allerAuxParametres,
            icon: const Icon(Icons.settings),
            label: const Text('Ouvrir les paramètres'),
          ),
        ],
      ),
    );
  }

  Widget _contenu(BuildContext context, DonneesExcel d) {
    final annee = widget.etat.anneeCourante;
    if (annee == null) {
      return _sansDonnees(
        'Aucune année scolaire. Créez-en une dans les paramètres.',
        Icons.event_outlined,
      );
    }
    if (d.classes.isEmpty) {
      return _sansDonnees(
        'Aucune classe pour cette année scolaire. Créez des classes et leurs matières '
        'dans les paramètres.',
        Icons.school_outlined,
      );
    }
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        TitreSection(
          'Fichiers Excel',
          sousTitre: 'Année ${annee.libelle} · exporter les données (Excel ou autre base de '
              'données), préparer les listes de notes des enseignants, importer des élèves '
              'et des notes.',
        ),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerLeft,
          child: SegmentedButton<_Vue>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: _Vue.exporter,
                label: Text('Exporter', key: Key('excel_vue_exporter')),
              ),
              ButtonSegment(
                value: _Vue.listes,
                label: Text('Listes pour les enseignants', key: Key('excel_vue_listes')),
              ),
              ButtonSegment(
                value: _Vue.importEleves,
                label: Text('Importer des élèves', key: Key('excel_vue_import_eleves')),
              ),
              ButtonSegment(
                value: _Vue.importNotes,
                label: Text('Importer des notes', key: Key('excel_vue_import_notes')),
              ),
            ],
            selected: {_vue},
            onSelectionChanged: (s) => setState(() => _vue = s.first),
          ),
        ),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.topLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: switch (_vue) {
              _Vue.exporter => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    VueExports(
                      etat: widget.etat,
                      donnees: d,
                      ouvreur: widget.ouvreur,
                      dossier: widget.dossier,
                      maintenant: widget.maintenant,
                    ),
                    const SizedBox(height: 24),
                    CarteEchange(
                      etat: widget.etat,
                      ouvreur: widget.ouvreur,
                      dossier: widget.dossier,
                      maintenant: widget.maintenant,
                    ),
                    const SizedBox(height: 24),
                    CarteCsv(
                      etat: widget.etat,
                      ouvreur: widget.ouvreur,
                      dossier: widget.dossier,
                      maintenant: widget.maintenant,
                    ),
                  ],
                ),
              _Vue.listes => VueListesVierges(
                  etat: widget.etat,
                  donnees: d,
                  ouvreur: widget.ouvreur,
                  dossier: widget.dossier,
                  maintenant: widget.maintenant,
                ),
              _Vue.importEleves => VueImportEleves(
                  etat: widget.etat,
                  donnees: d,
                  ouvreur: widget.ouvreur,
                  dossier: widget.dossier,
                  maintenant: widget.maintenant,
                  selecteur: widget.selecteur ?? choisirFichierEleves,
                ),
              _Vue.importNotes => VueImportNotes(
                  etat: widget.etat,
                  donnees: d,
                  ouvreur: widget.ouvreur,
                  dossier: widget.dossier,
                  maintenant: widget.maintenant,
                  selecteur: widget.selecteur ?? choisirFichierExcel,
                ),
            },
          ),
        ),
      ],
    );
  }
}
