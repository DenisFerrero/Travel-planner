import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/device_platform.dart';
import '../data/trip_models.dart';

/// Indicazioni verso un punto con l'app di navigazione: su Android un indirizzo `geo:` (Android propone le app
/// installate, es. Google Maps, OsmAnd, Organic Maps), altrove le indicazioni di Google Maps nel browser.
class NavigationLauncher {
  const NavigationLauncher();

  Future<bool> navigate({required double latitude, required double longitude, required String name, TravelMode? mode}) =>
      launchUrl(navigationUri(latitude: latitude, longitude: longitude, name: name, mode: mode, android: isAndroidDevice),
          mode: kIsWeb ? LaunchMode.platformDefault : LaunchMode.externalApplication, webOnlyWindowName: '_blank');
}

/// Indirizzo delle indicazioni; [android] sceglie `geo:` invece del link web.
Uri navigationUri({required double latitude, required double longitude, required String name, TravelMode? mode, required bool android}) {
  final point = '${latitude.toStringAsFixed(6)},${longitude.toStringAsFixed(6)}';
  if (android) {
    // Il nome tra parentesi diventa l'etichetta del segnaposto; le parentesi nel nome la spezzerebbero.
    final label = name.replaceAll(RegExp(r'[()]'), ' ').trim();
    return Uri.parse('geo:$point?q=$point(${Uri.encodeComponent(label)})');
  }
  return Uri.https('www.google.com', '/maps/dir/', {
    'api': '1',
    'destination': point,
    'travelmode': switch (mode) {
      TravelMode.bike => 'bicycling',
      TravelMode.car => 'driving',
      TravelMode.transit => 'transit',
      _ => 'walking',
    },
  });
}

final navigationLauncherProvider = Provider<NavigationLauncher>((ref) => const NavigationLauncher());
