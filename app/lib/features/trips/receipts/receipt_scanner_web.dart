import 'receipt_scanner.dart';

ReceiptScanner createReceiptScanner() => const _UnsupportedScanner();

class _UnsupportedScanner implements ReceiptScanner {
  const _UnsupportedScanner();

  @override
  bool get supported => false;

  @override
  Future<ScannedReceipt?> scan() async => null;
}
