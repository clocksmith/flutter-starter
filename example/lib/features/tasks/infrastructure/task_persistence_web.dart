import 'dart:js_interop';

import 'package:core/core.dart';

import 'task_persistence.dart';

@JS('globalThis.localStorage')
external _Storage get _localStorage;

extension type _Storage(JSObject _) implements JSObject {
  external String? getItem(String key);
  external void setItem(String key, String value);
}

/// Local development browser persistence. Not for secrets or multi-tab writes.
TaskPersistence createTaskPersistence() => _BrowserTaskPersistence();

final class _BrowserTaskPersistence implements TaskPersistence {
  String _key(SessionIdentity identity) =>
      'flutter-starter.demo.v1.${taskStorageKey(identity)}';

  @override
  String? read(SessionIdentity identity) =>
      _localStorage.getItem(_key(identity));

  @override
  void write(SessionIdentity identity, String ledger) =>
      _localStorage.setItem(_key(identity), ledger);
}
