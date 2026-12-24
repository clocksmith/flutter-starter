import 'package:core/core.dart';

import '../features/tasks/infrastructure/task_api.dart';
import '../features/tasks/infrastructure/task_persistence.dart';

/// Resolves a pre-verified identity at the composition boundary. This is not
/// itself authentication or proof of server authorization.
abstract interface class AuthPlugin {
  bool get singleWorkspace;
  SessionIdentity identityFor(String account);
}

/// Synthetic identity selector for local development only.
final class DemoAuth implements AuthPlugin {
  const DemoAuth({this.singleWorkspace = false});

  @override
  final bool singleWorkspace;

  @override
  SessionIdentity identityFor(String account) {
    if (account != 'A' && (account != 'B' || singleWorkspace)) {
      throw const AppFailure(FailureKind.unauthenticated);
    }
    return SessionIdentity(account);
  }
}

/// All app-specific plugin choices live at the composition root. The
/// repository's correctness (session revocation, idempotency and retry) is
/// mandatory even with the optional development recovery controls disabled.
final class TemplatePlugins {
  const TemplatePlugins({
    this.auth = const DemoAuth(),
    this.persistence,
    this.transport,
    this.recovery = true,
  });

  final AuthPlugin auth;
  final TaskPersistence? persistence;
  final TaskApi Function(SessionIdentity)? transport;
  final bool recovery;

  bool get showFailureControls => recovery && transport == null;
}
