import 'dart:convert';

import 'package:core/core.dart';

import '../domain/task.dart';
import 'task_api.dart';
import 'task_codec.dart';
import 'task_persistence.dart';

enum CompletionBehavior { succeed, reject, loseResponse }

/// Local development transport. The persistence plugin owns its task ledger.
final class MemoryTaskServer {
  MemoryTaskServer({
    this.latency = const Duration(milliseconds: 300),
    TaskPersistence? persistence,
  }) : persistence = persistence ?? MemoryTaskPersistence();

  final TaskPersistence persistence;

  final Duration latency;
  final Map<SessionIdentity, Map<String, Task>> _accounts = {};
  final Map<(SessionIdentity, String), (String, String, String, Task)>
  _results = {};
  final Map<SessionIdentity, CompletionBehavior> _nextCompletion = {};

  void simulateNextCompletion(
    SessionIdentity identity,
    CompletionBehavior behavior,
  ) {
    _nextCompletion[identity] = behavior;
  }

  int completionRequests = 0;

  TaskApi forAccount(SessionIdentity identity) => _AccountApi(this, identity);

  Map<String, Task> _tasks(SessionIdentity identity) {
    final existing = _accounts[identity];
    if (existing != null) return existing;
    try {
      final saved = persistence.read(identity);
      if (saved != null) {
        final ledger = (jsonDecode(saved) as Map).cast<String, Object?>();
        if (ledger['version'] != 1) {
          throw const FormatException('Ledger version');
        }
        final tasks = <String, Task>{};
        final results =
            <(SessionIdentity, String), (String, String, String, Task)>{};
        for (final row in ledger['tasks'] as List) {
          final task = decodeTask(row);
          if (tasks.containsKey(task.id)) {
            throw const FormatException('Duplicate task');
          }
          tasks[task.id] = task;
        }
        for (final row in ledger['results'] as List) {
          final entry = (row as Map).cast<String, Object?>();
          final id = entry['taskId'] as String;
          final result = decodeTask(entry['task']);
          final key = (identity, entry['operationId'] as String);
          final note = entry['note'] as String;
          if (!tasks.containsKey(id) ||
              id != result.id ||
              !result.completed ||
              result.note != note ||
              results.containsKey(key)) {
            throw const FormatException('Invalid operation receipt');
          }
          results[key] = (id, note, entry['etag'] as String, result);
        }
        _results.addAll(results);
        return _accounts[identity] = tasks;
      }
    } catch (_) {
      // Fail visibly. Never reset an unreadable or inaccessible ledger.
      throw const AppFailure(FailureKind.unavailable);
    }
    return _accounts[identity] = {
      '1': Task(
        id: '1',
        title: '${identity.accountId}: Plan the first release',
        revision: 7,
        versionToken: '"task-1-7"',
      ),
      '2': Task(
        id: '2',
        title: '${identity.accountId}: Review the checklist',
        revision: 1,
        versionToken: '"task-2-1"',
      ),
    };
  }

  void _record(
    SessionIdentity identity,
    String operationId,
    String id,
    String note,
    String etag,
    Task result,
  ) {
    final next = {..._tasks(identity), id: result};
    final key = (identity, operationId);
    final receipts = {
      for (final entry in _results.entries)
        if (entry.key.$1 == identity) entry.key: entry.value,
      key: (id, note, etag, result),
    };
    // Store the committed task and replay receipt as one ledger value. If the
    // write fails, don't publish a success or mutate in-memory state.
    try {
      persistence.write(
        identity,
        jsonEncode({
          'version': 1,
          'tasks': next.values.map(encodeTask).toList(),
          'results': [
            for (final entry in receipts.entries)
              {
                'operationId': entry.key.$2,
                'taskId': entry.value.$1,
                'note': entry.value.$2,
                'etag': entry.value.$3,
                'task': encodeTask(entry.value.$4),
              },
          ],
        }),
      );
    } catch (_) {
      throw const AppFailure(FailureKind.unavailable);
    }
    _accounts[identity] = next;
    _results[key] = (id, note, etag, result);
  }
}

final class _AccountApi implements TaskApi {
  _AccountApi(this.server, this.identity);
  final MemoryTaskServer server;
  final SessionIdentity identity;

  @override
  Future<List<Task>> list() async {
    final snapshot = server._tasks(identity).values.toList();
    await Future<void>.delayed(server.latency);
    return snapshot;
  }

  @override
  Future<Task> read(String id) async {
    final task = server._tasks(identity)[id];
    await Future<void>.delayed(server.latency);
    if (task == null) throw const AppFailure(FailureKind.validation);
    return task;
  }

  @override
  Future<Task> complete(
    String id, {
    required String note,
    required String etag,
    required String operationId,
  }) async {
    server.completionRequests++;
    server._tasks(identity);
    final key = (identity, operationId);
    final previous = server._results[key];
    if (previous != null) {
      await Future<void>.delayed(server.latency);
      if (previous.$1 != id || previous.$2 != note || previous.$3 != etag) {
        throw const AppFailure(FailureKind.validation);
      }
      return previous.$4;
    }
    final behavior =
        server._nextCompletion.remove(identity) ?? CompletionBehavior.succeed;
    await Future<void>.delayed(server.latency);
    final replay = server._results[key];
    if (replay != null) {
      if (replay.$1 != id || replay.$2 != note || replay.$3 != etag) {
        throw const AppFailure(FailureKind.validation);
      }
      return replay.$4;
    }
    if (behavior == CompletionBehavior.reject) {
      throw const AppFailure(FailureKind.validation);
    }
    final task = server._tasks(identity)[id];
    if (task == null) throw const AppFailure(FailureKind.validation);
    if (task.versionToken != etag) throw const AppFailure(FailureKind.conflict);
    if (task.completed || note.trim().isEmpty) {
      throw const AppFailure(FailureKind.validation);
    }
    final result = task.complete(
      note,
      revision: task.revision + 1,
      versionToken: '"task-$id-${task.revision + 1}"',
    );
    server._record(identity, operationId, id, note, etag, result);
    if (behavior == CompletionBehavior.loseResponse) {
      throw const AppFailure(FailureKind.unavailable);
    }
    return result;
  }
}
