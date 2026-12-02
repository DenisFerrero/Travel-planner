import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'receipt_camera_io.dart' if (dart.library.js_interop) 'receipt_camera_web.dart';

/// Foto di uno scontrino, da allegare alla nuova spesa.
typedef ReceiptPhoto = ({Uint8List bytes, String fileName});

/// Fotografa uno scontrino con la fotocamera del telefono. Importo e descrizione si scrivono a mano.
abstract class ReceiptCamera {
  /// Solo nell'app Android: sul web lo scontrino si allega dai documenti.
  bool get supported;

  /// Null se l'utente annulla.
  Future<ReceiptPhoto?> take();
}

final receiptCameraProvider = Provider<ReceiptCamera>((ref) => createReceiptCamera());
