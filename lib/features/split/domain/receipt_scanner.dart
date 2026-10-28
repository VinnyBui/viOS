import 'dart:typed_data';

import 'receipt.dart';

/// Reads a receipt photo.
///
/// Screens depend on this interface, not on the service behind it.
abstract interface class ReceiptScanner {
  /// [jpeg] is the photo, already shrunk for upload. Throws [ScanFailure]
  /// with a user-facing message on failure.
  Future<Receipt> scan(Uint8List jpeg);
}

class ScanFailure implements Exception {
  const ScanFailure(this.message);

  final String message;

  @override
  String toString() => 'ScanFailure: $message';
}
