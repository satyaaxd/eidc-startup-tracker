import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';
import 'package:web/web.dart' as web;

void downloadPdf(Uint8List bytes, String filename) =>
    downloadFile(bytes, filename, 'application/pdf');

void downloadFile(Uint8List bytes, String filename, String mime) {
  final file = web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: mime));
  final url = web.URL.createObjectURL(file);
  final a = web.HTMLAnchorElement()
    ..href = url
    ..download = filename;
  web.document.body!.appendChild(a);
  a.click();
  a.remove();
  Future<void>.delayed(
    const Duration(seconds: 30),
    () => web.URL.revokeObjectURL(url),
  );
}

Future<Uint8List?> pickDeck() async {
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = '.pdf,application/pdf';
  final selected = Completer<web.File?>();
  input.addEventListener(
    'cancel',
    ((web.Event _) => selected.complete(null)).toJS,
  );
  input.addEventListener(
    'change',
    ((web.Event _) => selected.complete(input.files?.item(0))).toJS,
  );
  input.click();
  final file = await selected.future;
  if (file == null) return null;
  if (file.size > 10 * 1024 * 1024) {
    throw const FormatException('Choose a PDF up to 10 MB.');
  }
  return (await file.arrayBuffer().toDart).toDart.asUint8List();
}
