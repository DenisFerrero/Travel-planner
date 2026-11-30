import 'dart:io';

import 'package:flutter/services.dart';
import 'package:google_mlkit_document_scanner/google_mlkit_document_scanner.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import 'receipt_reading.dart';
import 'receipt_scanner.dart';

ReceiptScanner createReceiptScanner() => const MlKitReceiptScanner();

/// Scanner di documenti e riconoscimento del testo di ML Kit, entrambi tramite Google Play services (il modello del
/// testo si scarica all'installazione, vedi AndroidManifest.xml). Tutto avviene sul telefono.
class MlKitReceiptScanner implements ReceiptScanner {
  const MlKitReceiptScanner();

  @override
  bool get supported => Platform.isAndroid;

  @override
  Future<ScannedReceipt?> scan() async {
    final path = await _capture();
    if (path == null) return null;

    final now = DateTime.now();
    final stamp = '${now.year}${_two(now.month)}${_two(now.day)}-${_two(now.hour)}${_two(now.minute)}${_two(now.second)}';
    return (bytes: await File(path).readAsBytes(), fileName: 'scontrino-$stamp.jpg', reading: await _read(path));
  }

  /// Testo della foto. Senza Google Play services (o con il modello non ancora scaricato) la lettura non è
  /// possibile: la spesa si apre comunque con la foto e l'importo da scrivere.
  Future<ReceiptReading> _read(String path) async {
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final text = await recognizer.processImage(InputImage.fromFilePath(path));
      return ReceiptReading([
        for (final block in text.blocks)
          for (final line in block.lines)
            ReceiptLine(line.text, left: line.boundingBox.left, top: line.boundingBox.top, right: line.boundingBox.right, bottom: line.boundingBox.bottom),
      ]);
    } on PlatformException {
      return const ReceiptReading([]);
    } finally {
      await recognizer.close();
    }
  }

  static String _two(int n) => n.toString().padLeft(2, '0');

  /// Percorso della foto; null se l'utente annulla.
  Future<String?> _capture() async {
    final scanner = DocumentScanner(
      options: DocumentScannerOptions(documentFormats: const {DocumentFormat.jpeg}, mode: ScannerMode.full, pageLimit: 1, isGalleryImport: true),
    );
    try {
      return (await scanner.scanDocument()).images?.firstOrNull;
    } on PlatformException catch (e) {
      if (e.message == 'Operation cancelled') return null;
      // Scanner non disponibile (es. telefono senza Google Play services): fotocamera normale.
      final photo = await ImagePicker().pickImage(source: ImageSource.camera, maxWidth: 2400, imageQuality: 85);
      return photo?.path;
    } finally {
      await scanner.close();
    }
  }
}
