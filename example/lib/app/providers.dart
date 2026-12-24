import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/tasks/domain/task.dart';
import '../features/tasks/infrastructure/memory_task_server.dart';
import '../features/tasks/infrastructure/task_api.dart';
import '../features/tasks/infrastructure/task_repository.dart';
import 'plugins.dart';

export '../features/tasks/presentation/task_providers.dart';

final sessionCoordinatorProvider = Provider<SessionCoordinator>(
  (ref) => throw StateError('Bootstrap must supply SessionCoordinator'),
);

final templatePluginsProvider = Provider<TemplatePlugins>(
  (ref) => const TemplatePlugins(),
);

final memoryServerProvider = Provider<MemoryTaskServer>(
  (ref) => MemoryTaskServer(
    persistence: ref.watch(templatePluginsProvider).persistence,
  ),
);

final taskApiFactoryProvider = Provider<TaskApi Function(SessionIdentity)>((
  ref,
) {
  final plugins = ref.watch(templatePluginsProvider);
  if (plugins.transport case final transport?) {
    if (plugins.auth is DemoAuth) {
      throw StateError(
        'Replace demo authentication before connecting transport',
      );
    }
    return transport;
  }
  return ref.watch(memoryServerProvider).forAccount;
});

final operationIdProvider = Provider<String Function()>((ref) {
  final random = Random.secure();
  return () => base64UrlEncode(List.generate(24, (_) => random.nextInt(256)));
});

final sessionStateProvider = NotifierProvider<SessionController, SessionState>(
  SessionController.new,
);

class SessionController extends Notifier<SessionState> {
  @override
  SessionState build() {
    final coordinator = ref.watch(sessionCoordinatorProvider);
    final subscription = coordinator.watch().listen((next) {
      if (ref.mounted) state = next;
    });
    ref.onDispose(() => unawaited(subscription.cancel()));
    return coordinator.state;
  }

  Future<void> activate(String account) async {
    final identity = ref
        .read(templatePluginsProvider)
        .auth
        .identityFor(account);
    await activateIdentity(identity);
  }

  /// A production sign-in adapter invokes this only after authentication and
  /// credential binding. SessionIdentity by itself grants no server access.
  Future<void> activateIdentity(SessionIdentity identity) async {
    try {
      await ref.read(sessionCoordinatorProvider).activate(identity);
    } on AppFailure {
      // The coordinator exposes a safe failure state through the subscription.
    }
  }

  Future<void> signOut() async {
    try {
      await ref.read(sessionCoordinatorProvider).signOut();
    } on AppFailure {
      // The session gate renders cleanup failures without old account content.
    }
  }
}

/// Called by the composition override; the implementation remains private to it.
TaskRepository? createTaskRepository(Ref ref) {
  final session = ref.watch(sessionStateProvider).session;
  if (session == null || !session.isActive) return null;
  final repository = SessionTaskRepository(
    session: session,
    api: ref.watch(taskApiFactoryProvider)(session.key.identity),
    newOperationId: ref.watch(operationIdProvider),
    diagnostics: ref.read(sessionCoordinatorProvider).diagnostics,
  );
  ref.onDispose(() => unawaited(repository.close()));
  return repository;
}
