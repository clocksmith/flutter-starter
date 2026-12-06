import 'dart:async';

import 'package:core/core.dart';
import 'package:test/test.dart';

/// A minimal whole-snapshot repository, written the way an app uses the gate.
/// The cases below are the races Cable Trader shipped before it had one.
final class _Shelf {
  _Shelf(this.read, this.act);

  final Future<String> Function() read;
  final Future<String> Function() act;
  final gate = SnapshotGate();
  String? shown;
  String? failure;
  int sent = 0;

  Future<void> refresh() async {
    final ticket = gate.beginRead();
    try {
      final state = await read();
      if (ticket.mayPublish) shown = state;
    } catch (error) {
      if (ticket.isNewest) failure = '$error';
    }
  }

  Future<bool> hold() async {
    if (!gate.tryBeginAction()) return false;
    sent++;
    try {
      shown = await act();
      return true;
    } finally {
      gate.endAction();
    }
  }
}

void main() {
  test(
    'a read started before a hold cannot replace the hold when it answers late',
    () async {
      final read = Completer<String>();
      final shelf = _Shelf(() => read.future, () async => 'held');
      final refreshing = shelf.refresh();
      await shelf.hold();
      expect(shelf.shown, 'held');
      read.complete('before hold');
      await refreshing;
      expect(shelf.shown, 'held');
    },
  );

  test(
    'a read that answers while an action is being sent is not shown',
    () async {
      final action = Completer<String>();
      final shelf = _Shelf(() async => 'before hold', () => action.future);
      final holding = shelf.hold();
      await shelf.refresh();
      expect(shelf.shown, isNull);
      action.complete('held');
      await holding;
      expect(shelf.shown, 'held');
    },
  );

  test('of two overlapping reads only the newer one is shown', () async {
    final reads = [Completer<String>(), Completer<String>()];
    var next = 0;
    final shelf = _Shelf(() => reads[next++].future, () async => 'held');
    final older = shelf.refresh();
    final newer = shelf.refresh();
    reads[1].complete('newer');
    await newer;
    reads[0].complete('older');
    await older;
    expect(shelf.shown, 'newer');
  });

  test(
    'an older read that fails after a newer one succeeded reports nothing',
    () async {
      final reads = [Completer<String>(), Completer<String>()];
      var next = 0;
      final shelf = _Shelf(() => reads[next++].future, () async => 'held');
      final older = shelf.refresh();
      final newer = shelf.refresh();
      reads[1].complete('newer');
      await newer;
      reads[0].completeError(const AppFailure(FailureKind.unavailable));
      await older;
      expect(shelf.shown, 'newer');
      expect(shelf.failure, isNull);
    },
  );

  test('a second action is refused while one is being sent', () async {
    final action = Completer<String>();
    final shelf = _Shelf(() async => 'shelf', () => action.future);
    final first = shelf.hold();
    expect(await shelf.hold(), isFalse);
    expect(shelf.sent, 1);
    action.complete('held');
    expect(await first, isTrue);
    expect(await shelf.hold(), isTrue);
    expect(shelf.sent, 2);
  });

  test('a failed action frees the gate', () async {
    final shelf = _Shelf(
      () async => 'shelf',
      () async => throw const AppFailure(FailureKind.unavailable),
    );
    await expectLater(shelf.hold(), throwsA(isA<AppFailure>()));
    expect(shelf.gate.acting, isFalse);
    await shelf.refresh();
    expect(shelf.shown, 'shelf');
  });

  test('ending an action that was not started is an error', () {
    expect(SnapshotGate().endAction, throwsStateError);
  });
}
