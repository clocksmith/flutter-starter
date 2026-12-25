import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

/// Characters drawn as emoji by default, pictographs, and the selector that
/// turns a symbol into one.
const _pattern = r'[\p{Emoji_Presentation}\u{1F000}-\u{1FAFF}\u{FE0F}]';
final _emoji = RegExp(_pattern, unicode: true);

void main() {
  test('no text file contains an emoji (AGENTS.md)', () {
    expect(_emoji.hasMatch('done \u{2705}'), isTrue);
    expect(_emoji.hasMatch('\u{2713} \u{2192} \u{00A9}'), isFalse);
    if (!FileSystemEntity.isDirectorySync('.git') &&
        !File('.git').existsSync()) {
      markTestSkipped('a downloaded archive does not list the project files');
      return;
    }
    final listed = Process.runSync('git', ['ls-files', '-z']);
    expect(listed.exitCode, 0, reason: '${listed.stderr}');
    final files = (listed.stdout as String)
        .split('\x00')
        .where((path) => path.isNotEmpty && File(path).existsSync())
        .toList();
    expect(files.length, greaterThan(50));
    final offenders = <String>[];
    for (final path in files) {
      final String text;
      try {
        text = utf8.decode(File(path).readAsBytesSync());
      } on FormatException {
        continue; // an image or another binary file
      }
      if (_emoji.hasMatch(text)) offenders.add(path);
    }
    expect(offenders, isEmpty);
  });
}
