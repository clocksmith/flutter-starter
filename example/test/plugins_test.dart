import 'dart:convert';
import 'dart:io';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:starter_example/app/plugins.dart';
import 'package:starter_example/features/tasks/infrastructure/memory_task_server.dart';
import 'package:starter_example/features/tasks/infrastructure/task_http_api.dart';
import 'package:starter_example/features/tasks/infrastructure/task_http_client.dart';
import 'package:starter_example/features/tasks/infrastructure/task_persistence.dart';
import 'package:starter_example/features/tasks/infrastructure/task_persistence_io.dart';

void main() {
  const a = SessionIdentity('A', tenantId: 'first');
  const b = SessionIdentity('B', tenantId: 'first');
  const tenantTwo = SessionIdentity('A', tenantId: 'second');

  test('local auth is explicitly limited and can use one workspace', () {
    const auth = DemoAuth();
    expect(auth.identityFor('B'), const SessionIdentity('B'));
    expect(() => auth.identityFor('unknown'), throwsA(isA<AppFailure>()));
    const local = DemoAuth(singleWorkspace: true);
    expect(local.identityFor('A'), const SessionIdentity('A'));
    expect(() => local.identityFor('B'), throwsA(isA<AppFailure>()));
    expect(const TemplatePlugins(recovery: false).showFailureControls, isFalse);
  });

  test(
    'restarted transport replays a persisted uncertain completion',
    () async {
      final persistence = MemoryTaskPersistence();
      final first = MemoryTaskServer(
        latency: Duration.zero,
        persistence: persistence,
      );
      final api = first.forAccount(a);
      final task = await api.read('1');
      first.simulateNextCompletion(a, CompletionBehavior.loseResponse);
      await expectLater(
        api.complete(
          '1',
          note: 'done',
          etag: task.versionToken,
          operationId: 'op',
        ),
        throwsA(
          isA<AppFailure>().having(
            (error) => error.kind,
            'kind',
            FailureKind.unavailable,
          ),
        ),
      );
      final restarted = MemoryTaskServer(
        latency: Duration.zero,
        persistence: persistence,
      );
      final replay = await restarted
          .forAccount(a)
          .complete(
            '1',
            note: 'done',
            etag: task.versionToken,
            operationId: 'op',
          );
      expect(replay.revision, task.revision + 1);
      expect((await restarted.forAccount(a).read('1')).note, 'done');
      expect((await restarted.forAccount(b).read('1')).completed, isFalse);
      expect(
        (await restarted.forAccount(tenantTwo).read('1')).completed,
        isFalse,
      );
      expect(taskStorageKey(a), isNot(taskStorageKey(tenantTwo)));
      await expectLater(
        restarted
            .forAccount(a)
            .complete(
              '1',
              note: 'different',
              etag: task.versionToken,
              operationId: 'op',
            ),
        throwsA(isA<AppFailure>()),
      );
    },
  );

  test('native persistence works across two adapter instances', () {
    final dir = Directory.systemTemp.createTempSync('starter-ledger-');
    addTearDown(() => dir.deleteSync(recursive: true));
    final first = FileTaskPersistence(dir);
    first.write(a, 'first');
    first.write(a, 'second');
    final reopened = FileTaskPersistence(dir);
    expect(reopened.read(a), 'second');
    expect(reopened.read(b), isNull);
    expect(reopened.read(tenantTwo), isNull);
  });

  test('corrupt ledger does not silently reset committed data', () async {
    final persistence = MemoryTaskPersistence()..write(a, 'invalid');
    final server = MemoryTaskServer(
      latency: Duration.zero,
      persistence: persistence,
    );
    await expectLater(server.forAccount(a).list(), throwsA(isA<AppFailure>()));
    expect(persistence.read(a), 'invalid');
  });

  test('failed persistence does not advance confirmed state', () async {
    final server = MemoryTaskServer(
      latency: Duration.zero,
      persistence: _ReadOnlyPersistence(),
    );
    final api = server.forAccount(a);
    final task = await api.read('1');
    await expectLater(
      api.complete(
        '1',
        note: 'done',
        etag: task.versionToken,
        operationId: 'op',
      ),
      throwsA(isA<AppFailure>()),
    );
    expect((await api.read('1')).revision, task.revision);
  });

  test(
    'HTTP transport binds validators and operation IDs, not accounts',
    () async {
      late TaskHttpRequest sent;
      final api = HttpTaskApi(
        baseUri: Uri.parse('https://example.test/api/'),
        send: (request) async {
          sent = request;
          return TaskHttpResponse(
            200,
            jsonEncode({
              'id': '1',
              'title': 'Task',
              'revision': 8,
              'versionToken': '"v8"',
              'completed': true,
              'note': 'done',
            }),
          );
        },
      );
      final task = await api.complete(
        '1',
        note: 'done',
        etag: '"v7"',
        operationId: 'op',
      );
      expect(sent.method, 'POST');
      expect(sent.uri.path, '/api/tasks/1/complete');
      expect(sent.headers['If-Match'], '"v7"');
      expect(sent.headers['Idempotency-Key'], 'op');
      expect(jsonDecode(sent.body!), {'note': 'done'});
      expect(task.versionToken, '"v8"');
    },
  );

  test(
    'the native client sends UTF-8 and headers, and follows no redirect',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      const note = 'Готово 完成';
      final received = <String>[];
      server.listen((request) async {
        received.add(await utf8.decoder.bind(request).join());
        received.add(request.headers.value('authorization') ?? '');
        received.add(request.headers.value('if-match') ?? '');
        final response = request.response;
        if (request.uri.path.endsWith('/moved')) {
          response.statusCode = HttpStatus.found;
          response.headers.set('location', '/api/tasks/1');
        } else {
          response.headers.contentType = ContentType.json;
          response.write(
            jsonEncode({
              'id': '1',
              'title': 'Task',
              'revision': 8,
              'versionToken': 'v8',
              'completed': true,
              'note': note,
            }),
          );
        }
        await response.close();
      });
      final api = HttpTaskApi(
        baseUri: Uri.parse('http://127.0.0.1:${server.port}/api/'),
        send: createTaskHttpSend(credentials: () => {'Authorization': 'test'}),
      );
      final task = await api.complete(
        '1',
        note: note,
        etag: 'v7',
        operationId: 'op',
      );
      expect(task.note, note);
      expect(received, [
        jsonEncode({'note': note}),
        'test',
        'v7',
      ]);

      received.clear();
      await expectLater(
        api.read('moved'),
        throwsA(
          isA<AppFailure>().having(
            (error) => error.kind,
            'kind',
            FailureKind.unexpected,
          ),
        ),
      );
      expect(received, hasLength(3));
    },
  );

  test('HTTP conflict and forbidden errors preserve typed failures', () async {
    for (final entry in {
      409: FailureKind.conflict,
      403: FailureKind.forbidden,
    }.entries) {
      final api = HttpTaskApi(
        baseUri: Uri.parse('https://example.test/api/'),
        send: (_) async => TaskHttpResponse(entry.key, 'private error'),
      );
      await expectLater(
        api.list(),
        throwsA(
          isA<AppFailure>().having((error) => error.kind, 'kind', entry.value),
        ),
      );
    }
  });
}

final class _ReadOnlyPersistence implements TaskPersistence {
  @override
  String? read(SessionIdentity identity) => null;

  @override
  void write(SessionIdentity identity, String ledger) =>
      throw UnsupportedError('write unavailable');
}
