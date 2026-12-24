import 'dart:io';

import 'package:core/core.dart';

import 'task_persistence.dart';

/// One local development process owns this explicit, app-private directory.
/// This is not encrypted storage, a multi-process database, or an auth store.
TaskPersistence createTaskPersistence() {
  const directory = String.fromEnvironment('STARTER_DATA_DIR');
  if (directory.isEmpty) return MemoryTaskPersistence();
  return FileTaskPersistence(Directory(directory));
}

final class FileTaskPersistence implements TaskPersistence {
  FileTaskPersistence(this.directory);
  final Directory directory;

  File _file(SessionIdentity identity) =>
      File('${directory.path}/${taskStorageKey(identity)}.json');

  @override
  String? read(SessionIdentity identity) {
    final file = _file(identity);
    return file.existsSync() ? file.readAsStringSync() : null;
  }

  @override
  void write(SessionIdentity identity, String ledger) {
    directory.createSync(recursive: true);
    final file = _file(identity);
    final temporary = File('${file.path}.tmp');
    temporary.writeAsStringSync(ledger, flush: true);
    temporary.renameSync(file.path);
  }
}
