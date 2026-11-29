import 'dart:convert';
import 'dart:io';

/// The previous file remains intact until the flushed replacement is ready.
Future<void> writeFileSafely(String path, List<int> bytes) async {
  final destination = File(path).absolute;
  final temporary = await File(
    '${destination.path}.writing-${DateTime.now().microsecondsSinceEpoch}',
  ).create(exclusive: true);
  try {
    await temporary.writeAsBytes(bytes, flush: true);
    await temporary.rename(destination.path);
  } finally {
    if (await temporary.exists()) await temporary.delete();
  }
}

Future<void> writeTextSafely(String path, String contents) =>
    writeFileSafely(path, utf8.encode(contents));
