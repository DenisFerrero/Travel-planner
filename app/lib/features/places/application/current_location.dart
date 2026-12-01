import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../../core/l10n.dart';

/// Posizione non disponibile (permesso negato, posizione spenta, nessun segnale): [message] è per l'utente.
class LocationUnavailable implements Exception {
  const LocationUnavailable(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Legge la posizione del dispositivo una volta sola, quando la si chiede per "Cosa c'è qui vicino". Nessun
/// tracciamento: non si ascoltano aggiornamenti, non si salva e non si manda ad altri che alla ricerca.
final currentLocationProvider = Provider<Future<({double latitude, double longitude})> Function()>((ref) => () async {
      try {
        if (!await Geolocator.isLocationServiceEnabled()) throw LocationUnavailable(l10n.nearbyLocationOff);
        var permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
          throw LocationUnavailable(l10n.nearbyLocationDenied);
        }
        // Basta la precisione di una via (su Android 12+ l'utente può concedere solo quella approssimativa).
        final position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium, timeLimit: Duration(seconds: 20)),
        );
        return (latitude: position.latitude, longitude: position.longitude);
      } on LocationUnavailable {
        rethrow;
      } catch (_) {
        throw LocationUnavailable(l10n.nearbyLocationFailed);
      }
    });
