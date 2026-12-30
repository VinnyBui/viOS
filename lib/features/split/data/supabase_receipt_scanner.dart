import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../domain/receipt.dart';
import '../domain/receipt_scanner.dart';

final receiptScannerProvider = Provider<ReceiptScanner>(
  (ref) => SupabaseReceiptScanner(ref.watch(supabaseClientProvider)),
);

/// Sends the photo to the `scan-receipt` edge function, which reads it with
/// Claude. The API key lives only in the function's secrets.
class SupabaseReceiptScanner implements ReceiptScanner {
  SupabaseReceiptScanner(
    this._client, {
    this.timeout = const Duration(seconds: 45),
  });

  final SupabaseClient _client;

  /// Reading a long receipt takes a while, but never this long.
  final Duration timeout;

  static const _function = 'scan-receipt';
  static const _typeIt = 'Type the items in instead.';

  @override
  Future<Receipt> scan(Uint8List jpeg) async {
    final FunctionResponse response;
    try {
      response = await _client.functions
          .invoke(
            _function,
            body: {'image': base64Encode(jpeg), 'media_type': 'image/jpeg'},
          )
          .timeout(timeout);
    } on TimeoutException {
      throw const ScanFailure("Reading the receipt took too long. $_typeIt");
    } on SocketException {
      throw const ScanFailure(
        'No connection, so the receipt can\'t be read. $_typeIt',
      );
    } on FunctionException catch (e) {
      throw ScanFailure(_message(e.status, e.details));
    }
    final data = response.data;
    if (data is! Map<String, Object?>) {
      throw const ScanFailure("Couldn't read this receipt. $_typeIt");
    }
    final receipt = Receipt.fromJson(data);
    if (receipt.isEmpty) {
      throw const ScanFailure(
        "Couldn't find any items. Try a flatter, brighter photo, or type "
        'them in.',
      );
    }
    return receipt;
  }

  /// The function answers errors with `{"error": "<code>"}`; anything
  /// else is never shown as is.
  static String _message(int status, Object? details) {
    final code = details is Map ? details['error'] : null;
    return switch ((status, code)) {
      (404, _) ||
      (_, 'not_configured') => "Scanning isn't set up yet. $_typeIt",
      (_, 'key_rejected') =>
        "The scanner's API key was refused. Check it in Supabase, or type "
            'the items in.',
      (401, _) => 'Your session ended. Sign in again.',
      (413, _) || (_, 'too_large') =>
        'That photo is too big to send. Try again, or type it in.',
      (_, 'not_a_receipt') =>
        "That doesn't look like a receipt. Try again, or type it in.",
      (_, 'daily_limit') =>
        "You've used today's 20 scans. Type the items in, or scan again "
            'tomorrow.',
      (429, _) => 'Too many scans at once. Wait a minute, or type it in.',
      _ => "Couldn't read this receipt. $_typeIt",
    };
  }
}
