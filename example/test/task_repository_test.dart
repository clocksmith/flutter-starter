import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:starter_example/features/tasks/domain/task.dart';
import 'package:starter_example/features/tasks/infrastructure/memory_task_server.dart';
import 'package:starter_example/features/tasks/infrastructure/task_api.dart';
import 'package:starter_example/features/tasks/infrastructure/task_repository.dart';

class ControlledApi implements TaskApi {
  final listResponse = Completer<List<Task>>();
  final writeResponse = Completer<Task>();
  int writes = 0;
  @override
  Future<List<Task>> list() => listResponse.future;
  @override
  Future<Task> read(String id) async => Task(
    id: id,
    title: 'Task',
    revision: 7,
    versionToken: 'opaque-token-from-server',
  );
  @override
  Future<Task> complete(
    String id, {
    required String note,
    required String etag,
    required String operationId,
  }) {
    expect(etag, 'opaque-token-from-server');
    writes++;
    return writeResponse.future;
  }
}

void main() {
  late SessionCoordinator coordinator;
  var operation = 0;
  setUp(() async {
    coordinator = SessionCoordinator();
    await coordinator.activate(const SessionIdentity('A'));
  });
  tearDown(() => coordinator.dispose());

  SessionTaskRepository repository(TaskApi api) => SessionTaskRepository(
    session: coordinator.state.session!,
    api: api,
    newOperationId: () => 'operation-${operation++}',
  );

  test(
    'late list cannot regress a write; duplicate taps share an operation',
    () async {
      final api = ControlledApi();
      final repo = repository(api);
      await repo.refresh('1');
      final refresh = repo.refreshList();
      final first = repo.complete('1', 'Original note');
      final second = repo.complete('1', 'A duplicate note');
      expect(identical(first, second), isTrue);
      expect(api.writes, 1);
      api.writeResponse.complete(
        const Task(
          id: '1',
          title: 'Task',
          revision: 8,
          versionToken: 'new-token',
          completed: true,
          note: 'Original note',
        ),
      );
      await first;
      api.listResponse.complete([
        const Task(
          id: '1',
          title: 'Task',
          revision: 7,
          versionToken: 'opaque-token-from-server',
        ),
      ]);
      await refresh;
      final detail = await repo.watch('1').first;
      expect(detail.task!.revision, 8);
      expect(detail.task!.completed, isTrue);
      expect(detail.task!.note, 'Original note');
    },
  );

  test(
    'list and detail share optimistic state and roll back rejection',
    () async {
      final server = MemoryTaskServer(latency: const Duration(milliseconds: 5));
      final repo = repository(server.forAccount(const SessionIdentity('A')));
      await repo.refreshList();
      final lists = <TaskListResource>[];
      final details = <TaskResource>[];
      final listSub = repo.watchList().listen(lists.add);
      final detailSub = repo.watch('1').listen(details.add);
      addTearDown(listSub.cancel);
      addTearDown(detailSub.cancel);
      server.simulateNextCompletion(
        const SessionIdentity('A'),
        CompletionBehavior.reject,
      );
      await expectLater(
        repo.complete('1', 'Draft'),
        throwsA(isA<AppFailure>()),
      );
      await Future<void>.delayed(Duration.zero);
      expect(
        lists.any(
          (list) =>
              list.tasks.first.pending && list.tasks.first.task!.completed,
        ),
        isTrue,
      );
      expect(
        details.any((detail) => detail.pending && detail.task!.completed),
        isTrue,
      );
      expect(details.last.task!.completed, isFalse);
      expect(lists.last.tasks.first.task!.completed, isFalse);
      expect(details.last.needsRetry, isFalse);
    },
  );

  test(
    'lost response retries original key, payload, and precondition',
    () async {
      final server = MemoryTaskServer(latency: Duration.zero);
      final repo = repository(server.forAccount(const SessionIdentity('A')));
      await repo.refresh('1');
      server.simulateNextCompletion(
        const SessionIdentity('A'),
        CompletionBehavior.loseResponse,
      );
      await expectLater(
        repo.complete('1', 'Original'),
        throwsA(isA<AppFailure>()),
      );
      expect((await repo.watch('1').first).needsRetry, isTrue);
      await repo.retryCompletion('1');
      final settled = await repo.watch('1').first;
      expect(settled.task!.note, 'Original');
      expect(settled.task!.revision, 8);
      expect(settled.needsRetry, isFalse);
      expect(server.completionRequests, 2);
    },
  );

  test('account switch closes streams and rejects a late write', () async {
    final api = ControlledApi();
    final repo = repository(api);
    await repo.refresh('1');
    final values = <TaskResource>[];
    final sub = repo.watch('1').listen(values.add);
    await Future<void>.delayed(Duration.zero);
    expect(repo.subscriberCount, 1);
    final writing = repo.complete('1', 'Private note');
    final expectation = expectLater(
      writing,
      throwsA(
        isA<AppFailure>().having(
          (e) => e.kind,
          'kind',
          FailureKind.sessionExpired,
        ),
      ),
    );
    await coordinator.activate(const SessionIdentity('B'));
    expect(repo.isClosed, isTrue);
    expect(repo.subscriberCount, 0);
    final count = values.length;
    api.writeResponse.complete(
      const Task(
        id: '1',
        title: 'A',
        revision: 8,
        versionToken: 'new-token',
        completed: true,
      ),
    );
    await expectation;
    await Future<void>.delayed(Duration.zero);
    expect(values.length, count);
    await sub.cancel();
  });

  test(
    'subscription cancellation and resubscription preserve authority',
    () async {
      final repo = repository(
        MemoryTaskServer(latency: Duration.zero)
            .forAccount(const SessionIdentity('A')),
      );
      await repo.refresh('1');
      final subscription = repo.watch('1').listen((_) {});
      await Future<void>.delayed(Duration.zero);
      expect(repo.subscriberCount, 1);
      await subscription.cancel();
      expect(repo.subscriberCount, 0);
      await repo.complete('1', 'Done');
      expect((await repo.watch('1').first).task!.revision, 8);
    },
  );
  test('failure injection and idempotency are isolated by account', () async {
    final server = MemoryTaskServer(latency: Duration.zero);
    const a = SessionIdentity('A');
    const b = SessionIdentity('B');
    server.simulateNextCompletion(a, CompletionBehavior.reject);
    final apiB = server.forAccount(b);
    final beforeB = await apiB.read('1');
    final completedB = await apiB.complete(
      '1',
      note: 'B only',
      etag: beforeB.versionToken,
      operationId: 'same-operation',
    );
    expect(completedB.note, 'B only');
    final apiA = server.forAccount(a);
    final beforeA = await apiA.read('1');
    await expectLater(
      apiA.complete(
        '1',
        note: 'A only',
        etag: beforeA.versionToken,
        operationId: 'same-operation',
      ),
      throwsA(
        isA<AppFailure>().having(
          (error) => error.kind,
          'kind',
          FailureKind.validation,
        ),
      ),
    );
    expect((await apiA.read('1')).completed, isFalse);
    final completedA = await apiA.complete(
      '1',
      note: 'A only',
      etag: beforeA.versionToken,
      operationId: 'same-operation',
    );
    expect(completedA.note, 'A only');
    expect((await apiB.read('1')).note, 'B only');
  });

  test(
    'refresh resolves needsRetry on completion and populates raced list',
    () async {
      final server = MemoryTaskServer(latency: Duration.zero);
      final repo = repository(server.forAccount(const SessionIdentity('A')));
      await repo.refreshList();
      server.simulateNextCompletion(
        const SessionIdentity('A'),
        CompletionBehavior.loseResponse,
      );
      await expectLater(
        repo.complete('1', 'Stored note'),
        throwsA(isA<AppFailure>()),
      );
      final retryState = await repo.watch('1').first;
      expect(retryState.needsRetry, isTrue);
      expect(retryState.pendingNote, 'Stored note');
      expect(retryState.readFailure, isNull);
      expect(retryState.failure, FailureKind.unavailable);

      await repo.refresh('1');
      final resolved = await repo.watch('1').first;
      expect(resolved.task!.completed, isTrue);
      expect(resolved.needsRetry, isFalse);
      expect(resolved.pendingNote, isNull);
      expect(resolved.failure, isNull);

      final api = ControlledApi();
      final raceRepo = repository(api);
      final listFuture = raceRepo.refreshList();
      await raceRepo.refresh('1');
      final writeFuture = raceRepo.complete('1', 'First');
      api.writeResponse.complete(
        const Task(
          id: '1',
          title: 'Task',
          revision: 8,
          versionToken: 'v8',
          completed: true,
          note: 'First',
        ),
      );
      await writeFuture;
      api.listResponse.complete([
        const Task(
          id: '1',
          title: 'Task',
          revision: 7,
          versionToken: 'opaque-token-from-server',
        ),
        const Task(id: '2', title: 'Second', revision: 1, versionToken: 'v1'),
      ]);
      await listFuture;
      final list = await raceRepo.watchList().first;
      expect(list.loaded, isTrue);
      expect(list.tasks.map((item) => item.task!.id), ['1', '2']);
      expect(list.tasks.first.task!.completed, isTrue);
    },
  );

  test(
    'refresh sets conflict failure if another writer completed the task',
    () async {
      final base = MemoryTaskServer(latency: Duration.zero);
      final apiA = base.forAccount(const SessionIdentity('A'));
      final externalApi = _CompletedElsewhereApi(apiA);
      final repo = repository(externalApi);
      await repo.refresh('1');
      externalApi.failNextWrite = FailureKind.unavailable;
      await expectLater(
        repo.complete('1', 'My note'),
        throwsA(isA<AppFailure>()),
      );
      expect((await repo.watch('1').first).needsRetry, isTrue);

      externalApi.externalTask = const Task(
        id: '1',
        title: 'Task',
        revision: 9,
        versionToken: 'v9',
        completed: true,
        note: 'Completed by someone else',
      );
      await repo.refresh('1');
      final conflicted = await repo.watch('1').first;
      expect(conflicted.needsRetry, isFalse);
      expect(conflicted.failure, FailureKind.conflict);
    },
  );

  test(
    'a refused completion still says conflict after the newer task is read',
    () async {
      final base = MemoryTaskServer(latency: Duration.zero);
      final api = _CompletedElsewhereApi(
        base.forAccount(const SessionIdentity('A')),
      );
      final repo = repository(api);
      await repo.refresh('1');
      api.failNextWrite = FailureKind.conflict;
      api.externalTask = const Task(
        id: '1',
        title: 'Task',
        revision: 9,
        versionToken: 'v9',
        completed: true,
        note: 'Completed by someone else',
      );
      await expectLater(
        repo.complete('1', 'My note'),
        throwsA(isA<AppFailure>()),
      );
      final shown = await repo
          .watch('1')
          .firstWhere((resource) => resource.task!.completed)
          .timeout(const Duration(seconds: 5));
      expect(shown.task!.note, 'Completed by someone else');
      expect(shown.needsRetry, isFalse);
      expect(shown.failure, FailureKind.conflict);

      await repo.refresh('1');
      expect((await repo.watch('1').first).failure, isNull);
    },
  );

  group('a conflict is not cleared by a read in the background', () {
    const elsewhere = Task(
      id: '1',
      title: 'Task',
      revision: 9,
      versionToken: 'v9',
      completed: true,
      note: 'Completed by someone else',
    );
    late _QueuedReadApi api;
    late SessionTaskRepository repo;
    setUp(() async {
      api = _QueuedReadApi();
      repo = repository(api);
      final read = repo.refresh('1');
      api.reads.single.complete(_task(revision: 1, title: 'Task'));
      await read;
    });
    Future<FailureKind?> failure() async =>
        (await repo.watch('1').first).failure;
    Future<void> refuse(FailureKind kind) {
      api.refusal = kind;
      return expectLater(
        repo.complete('1', 'My note'),
        throwsA(isA<AppFailure>()),
      );
    }

    test('when a slow list read ends last', () async {
      final list = repo.refreshList();
      await refuse(FailureKind.conflict);
      api.reads[1].complete(elsewhere);
      await pumpEventQueue();
      api.lists.single.complete([elsewhere]);
      await list;
      expect(await failure(), FailureKind.conflict);
    });

    test('when two reads find a task whose answer was lost', () async {
      await refuse(FailureKind.unavailable);
      final list = repo.refreshList();
      final read = repo.refresh('1');
      api.lists.single.complete([elsewhere]);
      await list;
      api.reads[1].complete(elsewhere);
      await read;
      expect(await failure(), FailureKind.conflict);
    });

    test(
      'when the first read fails and a list brings the newer task',
      () async {
        await refuse(FailureKind.conflict);
        api.reads[1].completeError(const AppFailure(FailureKind.unavailable));
        await pumpEventQueue();
        final list = repo.refreshList();
        api.lists.single.complete([elsewhere]);
        await list;
        expect(await failure(), FailureKind.conflict);
      },
    );
  });

  test('a server that never answers is reported unavailable and a completion stays retryable', () async {
    final api = ControlledApi();
    final repo = SessionTaskRepository(
      session: coordinator.state.session!,
      api: api,
      newOperationId: () => 'operation-${operation++}',
      requestTimeout: const Duration(milliseconds: 20),
    );
    // Watching starts the first read, which the server never answers.
    final list = await repo
        .watchList()
        .firstWhere((list) => list.failure != null)
        .timeout(const Duration(seconds: 5));
    expect(list.loading, isFalse);
    expect(list.failure, FailureKind.unavailable);

    await repo.refresh('1');
    await expectLater(
      repo.complete('1', 'My note'),
      throwsA(
        isA<AppFailure>().having(
          (e) => e.kind,
          'kind',
          FailureKind.unavailable,
        ),
      ),
    );
    final stalled = await repo.watch('1').first;
    expect(stalled.pending, isFalse);
    expect(stalled.needsRetry, isTrue);
    expect(stalled.failure, FailureKind.unavailable);
  });

  test(
    'of two overlapping reads of a task only the newer one is shown',
    () async {
      final api = _QueuedReadApi();
      final repo = repository(api);
      final older = repo.refresh('1');
      final newer = repo.refresh('1');
      api.reads[1].complete(_task(revision: 2, title: 'Newer'));
      await newer;
      api.reads[0].complete(_task(revision: 1, title: 'Older'));
      await older;
      expect((await repo.watch('1').first).task!.title, 'Newer');
    },
  );

  test(
    'an older read that fails after a newer one succeeded reports nothing',
    () async {
      final api = _QueuedReadApi();
      final repo = repository(api);
      final older = repo.refresh('1');
      final newer = repo.refresh('1');
      api.reads[1].complete(_task(revision: 2, title: 'Newer'));
      await newer;
      api.reads[0].completeError(const AppFailure(FailureKind.unavailable));
      await older;
      final resource = await repo.watch('1').first;
      expect(resource.task!.title, 'Newer');
      expect(resource.readFailure, isNull);
      expect(resource.loading, isFalse);
    },
  );
}

final class _CompletedElsewhereApi implements TaskApi {
  _CompletedElsewhereApi(this.inner);
  final TaskApi inner;
  FailureKind? failNextWrite;
  Task? externalTask;

  @override
  Future<List<Task>> list() => inner.list();

  @override
  Future<Task> read(String id) async => externalTask ?? await inner.read(id);

  @override
  Future<Task> complete(
    String id, {
    required String note,
    required String etag,
    required String operationId,
  }) async {
    if (failNextWrite case final kind?) {
      failNextWrite = null;
      throw AppFailure(kind);
    }
    return inner.complete(id, note: note, etag: etag, operationId: operationId);
  }
}

Task _task({required int revision, required String title}) =>
    Task(id: '1', title: title, revision: revision, versionToken: 'v$revision');

final class _QueuedReadApi implements TaskApi {
  final reads = <Completer<Task>>[];
  final lists = <Completer<List<Task>>>[];
  FailureKind refusal = FailureKind.conflict;

  @override
  Future<List<Task>> list() {
    final list = Completer<List<Task>>();
    lists.add(list);
    return list.future;
  }

  @override
  Future<Task> read(String id) {
    final read = Completer<Task>();
    reads.add(read);
    return read.future;
  }

  @override
  Future<Task> complete(
    String id, {
    required String note,
    required String etag,
    required String operationId,
  }) async => throw AppFailure(refusal);
}
