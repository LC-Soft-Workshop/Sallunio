import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as image;

const maxImportBytes = 128 * 1024 * 1024;
Future<String> readImportFile(String path) async {
  final chunks = BytesBuilder(copy: false);
  await for (final chunk in File(path).openRead()) {
    if (chunks.length + chunk.length > maxImportBytes) {
      throw const FormatException(
        'Ce fichier dépasse 128 Mo. Importer moins d’événements ou d’images à la fois.',
      );
    }
    chunks.add(chunk);
  }
  return utf8.decode(chunks.takeBytes());
}

/// Check dimensions before allocating the decoded pixel buffer.
void validatePlanImage(dynamic encoded) {
  try {
    if (encoded is! String || encoded.length > 16000000) {
      throw const FormatException();
    }
    final bytes = base64Decode(encoded);
    const signature = [137, 80, 78, 71, 13, 10, 26, 10];
    if (bytes.length < 33 ||
        List.generate(8, (i) => bytes[i] != signature[i]).any((v) => v) ||
        ascii.decode(bytes.sublist(12, 16)) != 'IHDR') {
      throw const FormatException();
    }
    final header = ByteData.sublistView(bytes);
    final width = header.getUint32(16), height = header.getUint32(20);
    if (width < 1 ||
        height < 1 ||
        width > 8192 ||
        height > 8192 ||
        width * height > 16000000) {
      throw const FormatException();
    }
    final decoded = image.decodePng(bytes, frame: 0);
    if (decoded == null || decoded.width != width || decoded.height != height) {
      throw const FormatException();
    }
  } catch (_) {
    throw const FormatException(
      'Image du plan invalide ou trop grande. Remplacer l’image par un PNG valide (16 millions de pixels maximum).',
    );
  }
}
