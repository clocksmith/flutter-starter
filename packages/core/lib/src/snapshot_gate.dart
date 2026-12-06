/// Keeps a view built from whole snapshots consistent when reads and actions
/// overlap.
///
/// Some services answer every read and every action with the whole state.
/// Then three things go wrong without a guard: a read that started before an
/// action answers after it and puts back the state from before the action; an
/// older read answers after a newer one; and a second tap sends a second
/// action whose answer races the first. Call [beginRead] before each read and
/// publish its answer only if [SnapshotRead.mayPublish]; send actions through
/// [tryBeginAction] and [endAction].
final class SnapshotGate {
  int _reads = 0;

  /// Changes when an action starts and when it ends, so a read that
  /// overlapped any part of an action can tell.
  int _actions = 0;
  bool _acting = false;

  /// Whether an action is being sent.
  bool get acting => _acting;

  /// Starts a read. Starting another read makes this one stale.
  SnapshotRead beginRead() => SnapshotRead._(this, ++_reads, _actions);

  /// Starts an action, or returns false when one is already being sent.
  ///
  /// A refused action must not be sent: its answer would race the first one
  /// to decide the state.
  bool tryBeginAction() {
    if (_acting) return false;
    _acting = true;
    _actions++;
    return true;
  }

  /// Ends the action started by [tryBeginAction], whether it succeeded or not.
  void endAction() {
    if (!_acting) throw StateError('No action is being sent');
    _acting = false;
    _actions++;
  }
}

/// One read started by [SnapshotGate.beginRead].
final class SnapshotRead {
  SnapshotRead._(this._gate, this._read, this._actionsAtStart);

  final SnapshotGate _gate;
  final int _read;
  final int _actionsAtStart;

  /// Whether no later read has started. Report a failure only for the newest
  /// read; an older read's failure describes a request nobody waits for.
  bool get isNewest => _read == _gate._reads;

  /// Whether the answer may replace the shown state: this is the newest read
  /// and no action was being sent at any time while it ran. An action's own
  /// answer carries the state after it.
  bool get mayPublish =>
      isNewest && !_gate._acting && _actionsAtStart == _gate._actions;
}
