/// Système sur lequel GESCO tourne et ce qu'il permet de faire.
///
/// Tout ce qui dépend du système (ouvrir un fichier, partager, choisir un
/// dossier, présenter les boutons adaptés) passe par cette classe, pour que le
/// choix soit le même partout et que les tests puissent simuler Android.
library;

import 'dart:io' show Platform;

enum SystemeHote { windows, macos, linux, android, ios, autre }

/// Traduit `Platform.operatingSystem` (« windows », « android »...).
SystemeHote systemeDepuisNom(String nom) => switch (nom) {
      'windows' => SystemeHote.windows,
      'macos' => SystemeHote.macos,
      'linux' => SystemeHote.linux,
      'android' => SystemeHote.android,
      'ios' => SystemeHote.ios,
      _ => SystemeHote.autre,
    };

class Plateforme {
  const Plateforme(this.systeme);

  /// Système de l'appareil courant.
  factory Plateforme.detectee() =>
      Plateforme(systemeDepuisNom(Platform.operatingSystem));

  final SystemeHote systeme;

  /// Plateforme utilisée par l'application. Les tests la remplacent par
  /// [simuler] pour vérifier le comportement sous Android sans téléphone.
  static Plateforme courante = Plateforme.detectee();

  /// Remplace la plateforme courante (tests uniquement) ; retourne l'ancienne.
  static Plateforme simuler(SystemeHote systeme) {
    final ancienne = courante;
    courante = Plateforme(systeme);
    return ancienne;
  }

  bool get estAndroid => systeme == SystemeHote.android;
  bool get estWindows => systeme == SystemeHote.windows;

  /// Téléphone ou tablette : écran tactile, pas de gestionnaire de fichiers
  /// ouvert depuis l'application, partage par la feuille du système.
  bool get estMobile => systeme == SystemeHote.android || systeme == SystemeHote.ios;

  /// Vrai si « Ouvrir le dossier » a un sens (explorateur de fichiers du PC).
  bool get peutOuvrirDossier => !estMobile;

  /// Vrai si la feuille de partage du système est proposée.
  bool get peutPartager => estMobile;
}
