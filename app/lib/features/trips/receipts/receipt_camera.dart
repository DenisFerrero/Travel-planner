import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'receipt_camera_io.dart' if (dart.library.js_interop) 'receipt_camera_web.dart';

/// Foto di uno scontrino, da allegare alla nuova spesa.
typedef ReceiptPhoto = ({Uint8List bytes, String fileName});

/// Fotografa uno scontrino (o dove è rimasta l'auto) con la fotocamera del telefono. Importo e descrizione si scrivono a
/// mano.
abstract class ReceiptCamera {
  /// Solo nell'app Android: sul web lo scontrino si allega dai documenti.
  bool get supported;

  /// Null se l'utente annulla. [name]: inizio del nome del file ("scontrino-20270411-0930.jpg").
  Future<ReceiptPhoto?> take({String name = 'scontrino'});
}

final receiptCameraProvider = Provider<ReceiptCamera>((ref) => createReceiptCamera());
