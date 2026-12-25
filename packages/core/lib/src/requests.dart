import 'dart:async';

import 'failure.dart';

/// The failure category for a non-2xx HTTP status.
///
/// A failing, slow or overloaded service (5xx, 408, 429) is
/// [FailureKind.unavailable]: the request itself may be fine and can be
/// retried. A stale version (409, 412) is [FailureKind.conflict]. The remaining
/// 4xx statuses say the request was wrong. Anything else, such as a redirect
/// the client did not follow, is [FailureKind.unexpected].
FailureKind failureForStatus(int status) {
  if (status >= 200 && status < 300) {
    throw ArgumentError.value(status, 'status', 'is a success status');
  }
  if (status == 401) return FailureKind.unauthenticated;
  if (status == 403) return FailureKind.forbidden;
  if (status == 409 || status == 412) return FailureKind.conflict;
  if (status == 408 || status == 429 || status >= 500) {
    return FailureKind.unavailable;
  }
  if (status < 400) return FailureKind.unexpected;
  return FailureKind.validation;
}

/// Waits at most [limit] for [work], then fails with [FailureKind.unavailable].
///
/// Without a limit, a server that accepts the connection and never answers
/// leaves the caller loading forever. The work itself is not cancelled; the
/// transport adapter should also abandon it, for example by closing its client.
Future<T> withDeadline<T>(Future<T> work, Duration limit) => work.timeout(
  limit,
  onTimeout: () => throw AppFailure(
    FailureKind.unavailable,
    cause: TimeoutException('no answer', limit),
  ),
);
