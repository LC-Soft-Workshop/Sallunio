import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/domain.dart';
import 'package:tableo/storage.dart';

void main() {
  test(
    'Guidance preference survives restart without changing events',
    () async {
      await Directory('tmp').create(recursive: true);
      final directory = await Directory('tmp').createTemp('guidance-');
      final first = Store();
      await first.open(path: directory.path);
      final event = newProject('Fictif');
      await first.save(event);
      final before = await first.db.query('projects');
      await first.saveGuidance(false);
      await first.saveCounters(false);
      expect(first.guidanceEnabled, isFalse);
      expect(await first.db.query('projects'), before);
      await first.close();
      final second = Store();
      await second.open(path: directory.path);
      expect(second.guidanceEnabled, isFalse);
      expect(second.showCounters, isFalse);
      expect(await second.load(), [event]);
      await second.saveGuidance(true);
      await second.close();
      await directory.delete(recursive: true);
    },
  );
}
