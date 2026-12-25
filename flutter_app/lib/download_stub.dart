import 'dart:typed_data';

void downloadPdf(Uint8List bytes, String filename) =>
    throw UnsupportedError('PDF downloads require Flutter Web.');

Future<Uint8List?> pickDeck() async =>
    throw UnsupportedError('PDF uploads require Flutter Web.');

void downloadFile(Uint8List bytes, String filename, String mime) =>
    throw UnsupportedError('Downloads require Flutter Web.');
