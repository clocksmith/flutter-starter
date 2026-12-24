import 'dart:convert';

import 'package:core/core.dart';

/// Stores only the demo task ledger, never identity proofs or credentials.
/// An account and its tenant form one storage key; session generations do not.
abstract interface class TaskPersistence {
  String? read(SessionIdentity identity);
  void write(SessionIdentity identity, String ledger);
}

String taskStorageKey(SessionIdentity identity) => base64UrlEncode(
  utf8.encode(jsonEncode([identity.accountId, identity.tenantId])),
);

/// Disabled durable persistence: isolated per app/test instance.
final class MemoryTaskPersistence implements TaskPersistence {
  final _ledgers = <SessionIdentity, String>{};

  @override
  String? read(SessionIdentity identity) => _ledgers[identity];

  @override
  void write(SessionIdentity identity, String ledger) {
    _ledgers[identity] = ledger;
  }
}
