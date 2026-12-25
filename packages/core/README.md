# core

Pure Dart lifecycle and diagnostic primitives, with no Flutter or Riverpod imports.

```dart
final sessions = SessionCoordinator();
await sessions.activate(const SessionIdentity('account', tenantId: 'workspace'));
final session = sessions.state.session!;
session.registerCleanup(() => closeAccountResources());
final result = await fetchSomething();
session.requireActive();
publish(result);
```

The last example's resource, fetch, and publish functions are supplied by the consuming app. An active handle must be checked after each await. Attach listeners with `watch()` and cancel subscriptions when their owner ends.

Transitions revoke the old handle immediately, await registered cleanup, and expose only the latest requested session. Cleanup failure produces `SessionStatus.failed`; a later transition retries failed cleanups. A `prepare` callback that throws also produces `SessionStatus.failed`, after the cleanups it registered have run. A `watch()` listener may call `activate` or `signOut` while it is handling a state. Cleanup functions must be idempotent and asynchronous work must have app-defined timeouts so preparation cannot wait indefinitely. Token refresh for the same session should update credentials through the app's auth coordinator without calling `activate` again.

Requests to a server need a deadline and an honest failure category. `withDeadline(request, limit)` fails with `FailureKind.unavailable` when no answer arrives in time, so a stalled server cannot leave a screen loading forever; the transport adapter should also abandon the request. `failureForStatus(status)` maps a non-2xx HTTP status to a category: 5xx, 408 and 429 are `unavailable` (the request may be fine), 409 and 412 are `conflict`, and an unfollowed redirect is `unexpected`.

For a service that answers every read and action with the whole state, `SnapshotGate` keeps the shown state consistent. Call `beginRead()` before each read and publish its answer only if `mayPublish`; report a read failure only if `isNewest`. Send each action between `tryBeginAction()` and `endAction()`, and do not send one that is refused. This drops a late read that would undo an action, drops an older read that answers after a newer one, and stops a double tap from sending two actions.

`AppFailure` uses fixed categories. `Diagnostics` serializes only typed safe event fields. Domain failures and telemetry categories specific to an app belong to that app until multiple consumers establish a shared need.

Run `dart test` from this directory. `SessionCoordinator.dispose` returns a future; await it before disposing storage it depends on. Flutter widget tests must pump fake microtasks while awaiting cleanup futures created inside their fake clock.
