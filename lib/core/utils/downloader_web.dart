// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:html' as html;
import 'dart:typed_data';

void downloadBytes(Uint8List bytes, String filename, {String? mimeType}) {
  final blob = html.Blob([bytes], mimeType);
  final url = html.Url.createObjectUrlFromBlob(blob);
  final link = html.AnchorElement(href: url)..setAttribute('download', filename);
  html.document.body?.append(link);
  link
    ..click()
    ..remove();
  // Safari still reads the file after the click.
  Future.delayed(const Duration(minutes: 1), () => html.Url.revokeObjectUrl(url));
}

void openLink(String url) => html.window.open(url, '_blank');

void openInNewTab(Uint8List bytes, String mimeType) {
  final blob = html.Blob([bytes], mimeType);
  final url = html.Url.createObjectUrlFromBlob(blob);
  html.window.open(url, '_blank');
}
