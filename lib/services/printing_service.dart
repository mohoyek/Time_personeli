import 'dart:typed_data';

import 'package:printing/printing.dart';

/// Thin wrapper over the `printing` plugin.
///
/// On Windows this opens the system print dialog (direct print). On Android
/// and iOS it opens the platform print sheet, which also offers saving/sharing.
class PrintingService {
  const PrintingService();

  Future<bool> printPdf(Uint8List bytes) async {
    try {
      return await Printing.layoutPdf(
        name: 'time_personeli',
        onLayout: (PdfPageFormat format) async => bytes,
      );
    } catch (_) {
      return false;
    }
  }

  Future<bool> sharePdf(Uint8List bytes, String filename) async {
    try {
      return await Printing.sharePdf(bytes: bytes, filename: filename);
    } catch (_) {
      return false;
    }
  }
}
