import 'dart:io';

import 'package:image_picker/image_picker.dart';

import 'receipt_camera.dart';

ReceiptCamera createReceiptCamera() => const PhoneReceiptCamera();

/// Fotocamera del telefono tramite image_picker: nessun servizio esterno.
class PhoneReceiptCamera implements ReceiptCamera {
  const PhoneReceiptCamera();

  @override
  bool get supported => Platform.isAndroid;

  @override
  Future<ReceiptPhoto?> take({String name = 'scontrino'}) async {
    final photo = await ImagePicker().pickImage(source: ImageSource.camera, maxWidth: 2400, imageQuality: 85);
    if (photo == null) return null;

    final now = DateTime.now();
    final stamp = '${now.year}${_two(now.month)}${_two(now.day)}-${_two(now.hour)}${_two(now.minute)}${_two(now.second)}';
    return (bytes: await photo.readAsBytes(), fileName: '$name-$stamp.jpg');
  }

  static String _two(int n) => n.toString().padLeft(2, '0');
}
