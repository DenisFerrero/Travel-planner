import 'receipt_camera.dart';

ReceiptCamera createReceiptCamera() => const _UnsupportedCamera();

class _UnsupportedCamera implements ReceiptCamera {
  const _UnsupportedCamera();

  @override
  bool get supported => false;

  @override
  Future<ReceiptPhoto?> take({String name = 'scontrino'}) async => null;
}
