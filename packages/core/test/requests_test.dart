import 'dart:async';

import 'package:core/core.dart';
import 'package:test/test.dart';

Matcher _fails(FailureKind kind) =>
    throwsA(isA<AppFailure>().having((e) => e.kind, 'kind', kind));

void main() {
  test('server errors are not reported as a mistake in the request', () {
    for (final status in [500, 502, 503, 504, 408, 429]) {
      expect(
        failureForStatus(status),
        FailureKind.unavailable,
        reason: '$status',
      );
    }
    expect(failureForStatus(400), FailureKind.validation);
    expect(failureForStatus(404), FailureKind.validation);
    expect(failureForStatus(422), FailureKind.validation);
    expect(failureForStatus(401), FailureKind.unauthenticated);
    expect(failureForStatus(403), FailureKind.forbidden);
    expect(failureForStatus(409), FailureKind.conflict);
    expect(failureForStatus(412), FailureKind.conflict);
    expect(failureForStatus(302), FailureKind.unexpected);
  });

  test('a success status is not a failure', () {
    expect(() => failureForStatus(200), throwsArgumentError);
    expect(() => failureForStatus(204), throwsArgumentError);
  });

  test('a request that never answers is reported unavailable', () async {
    final never = Completer<String>().future;
    await expectLater(
      withDeadline(never, const Duration(milliseconds: 20)).timeout(
        const Duration(seconds: 5),
        onTimeout: () => throw StateError('the request never gave up waiting'),
      ),
      _fails(FailureKind.unavailable),
    );
  });

  test('an answer inside the deadline and its errors pass through', () async {
    expect(
      await withDeadline(Future.value('ok'), const Duration(seconds: 1)),
      'ok',
    );
    await expectLater(
      withDeadline<String>(
        Future.error(const AppFailure(FailureKind.conflict)),
        const Duration(seconds: 1),
      ),
      _fails(FailureKind.conflict),
    );
  });
}
