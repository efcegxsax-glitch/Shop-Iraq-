import 'package:mobile_scanner/mobile_scanner.dart';

const _formats = [BarcodeFormat.qrCode];

/// Before the camera starts: nothing to prepare on a phone.
void prepareQrReader() {}

Future<List<String>> readQrImage(String path) async {
  final found = await MobileScannerPlatform.instance.analyzeImage(
    path,
    formats: _formats,
  );
  return [
    for (final c in found?.barcodes ?? const <Barcode>[])
      if (c.format == BarcodeFormat.qrCode && c.rawValue != null) c.rawValue!,
  ];
}
