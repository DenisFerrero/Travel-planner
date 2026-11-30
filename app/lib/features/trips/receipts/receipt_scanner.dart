import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'receipt_reading.dart';
import 'receipt_scanner_io.dart' if (dart.library.js_interop) 'receipt_scanner_web.dart';

/// Scontrino fotografato: l'immagine da allegare alla spesa e il testo letto.
typedef ScannedReceipt = ({Uint8List bytes, String fileName, ReceiptReading reading});

/// Fotografa uno scontrino e ne legge il testo sul dispositivo, senza inviarlo a nessun servizio.
abstract class ReceiptScanner {
  /// Solo nell'app Android: sul web lo scontrino si inserisce a mano.
  bool get supported;

  /// Null se l'utente annulla.
  Future<ScannedReceipt?> scan();
}

final receiptScannerProvider = Provider<ReceiptScanner>((ref) => createReceiptScanner());
