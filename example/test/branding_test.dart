import 'package:core/core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:starter_example/app/app.dart';
import 'package:starter_example/app/providers.dart';
import 'package:starter_example/features/tasks/infrastructure/memory_task_server.dart';
import 'package:starter_example/l10n/strings.dart';

void main() {
  testWidgets('a session change does not restart the app theme animation', (
    tester,
  ) async {
    final coordinator = SessionCoordinator();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      final closing = coordinator.dispose();
      await tester.pump();
      await closing;
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionCoordinatorProvider.overrideWithValue(coordinator),
          taskRepositoryProvider.overrideWith(createTaskRepository),
          memoryServerProvider.overrideWithValue(
            MemoryTaskServer(latency: Duration.zero),
          ),
        ],
        child: const StarterApp(),
      ),
    );
    await tester.pumpAndSettle();
    final before = Theme.of(tester.element(find.text(Strings.demo)));
    // Sign-in failure keeps the same screen mounted across a session change.
    await coordinator
        .activate(
          const SessionIdentity('A'),
          prepare: (_) async => throw const AppFailure(FailureKind.unavailable),
        )
        .then<void>((_) {}, onError: (Object _) {});
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text(Strings.sessionFailure), findsOneWidget);
    expect(
      identical(
        Theme.of(tester.element(find.text(Strings.sessionFailure))),
        before,
      ),
      isTrue,
    );
  });
}
