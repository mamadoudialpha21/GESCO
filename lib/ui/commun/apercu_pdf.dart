import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../../platform/fichiers_systeme.dart';
import '../../platform/impression.dart';
import '../../platform/plateforme.dart';
import '../theme.dart';
import 'dialogues.dart';

/// Aperçu page par page d'un PDF enregistré, avec impression par la boîte
/// d'impression du système (Windows, Android) et, sur téléphone, partage.
///
/// Le PDF imprimé est exactement le fichier enregistré : l'aperçu relit le
/// fichier, il ne refait aucun calcul.
class PageApercuPdf extends StatefulWidget {
  const PageApercuPdf({
    super.key,
    required this.chemin,
    this.titre,
    ServiceImpression? impression,
    FichiersSysteme? fichiers,
  })  : _impression = impression,
        _fichiers = fichiers;

  final String chemin;
  final String? titre;
  final ServiceImpression? _impression;
  final FichiersSysteme? _fichiers;

  /// Ouvre l'aperçu par-dessus la page courante.
  static Future<void> ouvrir(
    BuildContext context, {
    required String chemin,
    String? titre,
  }) {
    return Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PageApercuPdf(chemin: chemin, titre: titre),
      ),
    );
  }

  @override
  State<PageApercuPdf> createState() => _PageApercuPdfState();
}

class _PageApercuPdfState extends State<PageApercuPdf> {
  ServiceImpression get _impression => widget._impression ?? ServiceImpression.courant;
  FichiersSysteme get _fichiers => widget._fichiers ?? FichiersSysteme.courant;

  final List<Uint8List> _pages = [];
  StreamSubscription<Uint8List>? _abonnement;
  Uint8List? _octets;
  bool _chargement = true;
  bool _indisponible = false;
  String? _erreur;
  bool _impressionEnCours = false;

  String get _nom => widget.titre ?? p.basenameWithoutExtension(widget.chemin);

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    try {
      final octets = Uint8List.fromList(await File(widget.chemin).readAsBytes());
      if (!mounted) return;
      _octets = octets;
      final disponible = await _impression.apercuDisponible();
      if (!mounted) return;
      if (!disponible) {
        setState(() {
          _chargement = false;
          _indisponible = true;
        });
        return;
      }
      _abonnement = _impression.pagesApercu(octets).listen(
        (page) {
          if (mounted) setState(() => _pages.add(page));
        },
        onError: (Object e) {
          if (mounted) {
            setState(() {
              _chargement = false;
              _erreur = 'Impossible d\'afficher les pages : $e';
            });
          }
        },
        onDone: () {
          if (mounted) setState(() => _chargement = false);
        },
      );
    } on FileSystemException {
      if (!mounted) return;
      setState(() {
        _chargement = false;
        _erreur = 'Le fichier « ${p.basename(widget.chemin)} » est introuvable.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _chargement = false;
        _erreur = 'Impossible de préparer l\'aperçu : $e';
      });
    }
  }

  Future<void> _imprimer() async {
    final octets = _octets;
    if (octets == null || _impressionEnCours) return;
    setState(() => _impressionEnCours = true);
    try {
      final envoye = await _impression.imprimer(octets, _nom);
      if (!mounted) return;
      afficherMessage(
        context,
        envoye ? 'Document envoyé à l\'impression.' : 'Impression annulée.',
      );
    } catch (e) {
      if (mounted) {
        afficherMessage(context, 'Impression impossible : $e', erreur: true);
      }
    } finally {
      if (mounted) setState(() => _impressionEnCours = false);
    }
  }

  Future<void> _partager() async {
    final ok = await _fichiers.partager(widget.chemin, titre: _nom);
    if (!ok && mounted) {
      afficherMessage(context, 'Impossible de partager le fichier.', erreur: true);
    }
  }

  @override
  void dispose() {
    _abonnement?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final peutPartager = Plateforme.courante.peutPartager;
    return Scaffold(
      key: const Key('apercu_pdf'),
      appBar: AppBar(
        title: Text(
          'Aperçu · $_nom',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
      ),
      backgroundColor: CouleursGesco.fond,
      body: Column(
        children: [
          Expanded(child: _corps()),
          SafeArea(
            top: false,
            child: Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: CouleursGesco.bordure)),
              ),
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      key: const Key('apercu_imprimer'),
                      onPressed: (_octets == null || _impressionEnCours) ? null : _imprimer,
                      icon: const Icon(Icons.print_outlined),
                      label: const Text('Imprimer'),
                    ),
                  ),
                  if (peutPartager) ...[
                    const SizedBox(width: 10),
                    OutlinedButton.icon(
                      key: const Key('apercu_partager'),
                      onPressed: _partager,
                      icon: const Icon(Icons.share_outlined),
                      label: const Text('Partager'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _corps() {
    if (_erreur != null) {
      return _Message(_erreur!, cle: 'apercu_erreur', couleur: CouleursGesco.rouge);
    }
    if (_indisponible) {
      return const _Message(
        'L\'aperçu des pages n\'est pas disponible sur cet appareil. '
        'Le bouton « Imprimer » ouvre quand même la boîte d\'impression du système.',
        cle: 'apercu_indisponible',
      );
    }
    if (_pages.isEmpty) {
      return _chargement
          ? const Center(
              key: Key('apercu_chargement'),
              child: CircularProgressIndicator(),
            )
          : const _Message('Ce document ne contient aucune page.', cle: 'apercu_vide');
    }
    return ListView.separated(
      key: const Key('apercu_pages'),
      padding: const EdgeInsets.all(12),
      itemCount: _pages.length + (_chargement ? 1 : 0),
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, i) {
        if (i >= _pages.length) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(12),
              child: CircularProgressIndicator(),
            ),
          );
        }
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: CouleursGesco.bordure),
              ),
              child: Image.memory(
                _pages[i],
                key: Key('apercu_page_$i'),
                fit: BoxFit.fitWidth,
                width: double.infinity,
                gaplessPlayback: true,
                errorBuilder: (context, erreur, trace) => const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('Page illisible.'),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.texte, {required this.cle, this.couleur = CouleursGesco.gris});

  final String texte;
  final String cle;
  final Color couleur;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          texte,
          key: Key(cle),
          textAlign: TextAlign.center,
          style: TextStyle(color: couleur, fontSize: 15),
        ),
      ),
    );
  }
}
