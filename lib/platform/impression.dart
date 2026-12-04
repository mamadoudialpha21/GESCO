/// Impression avec aperçu : la boîte d'impression du système (Windows,
/// Android) et l'image des pages du PDF.
library;

import 'dart:typed_data';

import 'package:printing/printing.dart';

abstract class ServiceImpression {
  /// Ouvre la boîte d'impression du système pour ce PDF. Retourne vrai si le
  /// document a été envoyé à l'impression, faux si la personne a annulé.
  Future<bool> imprimer(Uint8List pdf, String nom);

  /// Pages du PDF en images PNG, dans l'ordre, pour l'aperçu.
  Stream<Uint8List> pagesApercu(Uint8List pdf, {double dpi = 110});

  /// Vrai si cet appareil sait afficher les pages du PDF.
  Future<bool> apercuDisponible();

  /// Utilisé par l'application ; les tests le remplacent.
  static ServiceImpression courant = ImpressionSysteme();
}

/// Implémentation réelle, par le paquet `printing`.
class ImpressionSysteme implements ServiceImpression {
  @override
  Future<bool> imprimer(Uint8List pdf, String nom) =>
      Printing.layoutPdf(onLayout: (format) async => pdf, name: nom);

  @override
  Stream<Uint8List> pagesApercu(Uint8List pdf, {double dpi = 110}) async* {
    await for (final page in Printing.raster(pdf, dpi: dpi)) {
      yield await page.toPng();
    }
  }

  @override
  Future<bool> apercuDisponible() async {
    try {
      final info = await Printing.info();
      return info.canRaster;
    } catch (_) {
      return false;
    }
  }
}
