import 'package:core/core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:starter_example/app/app.dart';
import 'package:starter_example/app/providers.dart';
import 'package:starter_example/app/plugins.dart';
import 'package:starter_example/l10n/strings.dart';
import 'package:starter_example/features/tasks/infrastructure/memory_task_server.dart';

Future<void> tapText(WidgetTester tester, String text) async {
  final target = find.text(text);
  await tester.ensureVisible(target);
  await tester.tap(target);
}

void main() {
  testWidgets('local workspace disables auth and recovery controls', (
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
          templatePluginsProvider.overrideWithValue(
            const TemplatePlugins(
              auth: DemoAuth(singleWorkspace: true),
              recovery: false,
            ),
          ),
          memoryServerProvider.overrideWithValue(
            MemoryTaskServer(latency: Duration.zero),
          ),
        ],
        child: const StarterApp(),
      ),
    );
    expect(find.text(Strings.accountB), findsNothing);
    await tapText(tester, Strings.openWorkspace);
    await tester.pumpAndSettle();
    await tapText(tester, 'A: Plan the first release');
    await tester.pumpAndSettle();
    expect(find.text(Strings.accountB), findsNothing);
    expect(find.text(Strings.rejectNext), findsNothing);
    expect(find.text(Strings.loseNext), findsNothing);
    expect(find.text(Strings.complete), findsOneWidget);
    await tapText(tester, Strings.closeWorkspace);
    await tester.pumpAndSettle();
    expect(find.text(Strings.openWorkspace), findsOneWidget);
  });

  testWidgets('list, detail, failure, retry, Back, and account replacement', (
    tester,
  ) async {
    final coordinator = SessionCoordinator();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      final closing = coordinator.dispose();
      await tester.pump();
      await closing;
    });
    final server = MemoryTaskServer(latency: Duration.zero);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionCoordinatorProvider.overrideWithValue(coordinator),
          taskRepositoryProvider.overrideWith(createTaskRepository),
          memoryServerProvider.overrideWithValue(server),
        ],
        child: const StarterApp(),
      ),
    );
    await tapText(tester, Strings.accountA);
    await tester.pumpAndSettle();
    await tapText(tester, 'A: Plan the first release');
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Keep this draft');
    await tester.pump();
    server.simulateNextCompletion(
      const SessionIdentity('A'),
      CompletionBehavior.reject,
    );
    await tapText(tester, Strings.complete);
    await tester.pumpAndSettle();
    expect(find.text('Keep this draft'), findsOneWidget);
    expect(find.text(Strings.failure(FailureKind.validation)), findsOneWidget);
    await tapText(tester, Strings.complete);
    await tester.pumpAndSettle();
    expect(find.text(Strings.completed), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text(Strings.completed), findsOneWidget);
    await tapText(tester, 'A: Review the checklist');
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Private A draft');
    await tapText(tester, Strings.rejectNext);
    await tester.pump();
    expect(find.text(Strings.failureArmed), findsOneWidget);
    await tapText(tester, Strings.accountB);
    await tester.pumpAndSettle();
    expect(find.text('Private A draft'), findsNothing);
    expect(find.text(Strings.failureArmed), findsNothing);
    expect(find.text('A: Review the checklist'), findsNothing);
    expect(find.text('B: Plan the first release'), findsOneWidget);
    expect(find.byType(BackButton), findsNothing);
    await tapText(tester, Strings.signOut);
    await tester.pumpAndSettle();
    expect(find.text(Strings.demo), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('pending A read cannot flash when B becomes ready', (
    tester,
  ) async {
    final coordinator = SessionCoordinator();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      final closing = coordinator.dispose();
      await tester.pump();
      await closing;
    });
    final server = MemoryTaskServer(latency: const Duration(seconds: 1));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionCoordinatorProvider.overrideWithValue(coordinator),
          taskRepositoryProvider.overrideWith(createTaskRepository),
          memoryServerProvider.overrideWithValue(server),
        ],
        child: const StarterApp(),
      ),
    );
    await tapText(tester, Strings.accountA);
    await tester.pump();
    await tester.pump();
    await tapText(tester, Strings.accountB);
    for (var frame = 0; frame < 15; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('A: Plan the first release'), findsNothing);
    }
    expect(find.text('B: Plan the first release'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'lost response keeps single retry button and preserves note on return',
    (tester) async {
      final coordinator = SessionCoordinator();
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        final closing = coordinator.dispose();
        await tester.pump();
        await closing;
      });
      final server = MemoryTaskServer(latency: Duration.zero);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionCoordinatorProvider.overrideWithValue(coordinator),
            taskRepositoryProvider.overrideWith(createTaskRepository),
            memoryServerProvider.overrideWithValue(server),
          ],
          child: const StarterApp(),
        ),
      );
      await tapText(tester, Strings.accountA);
      await tester.pumpAndSettle();
      await tapText(tester, 'A: Plan the first release');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Preserved note');
      await tester.pump();
      await tapText(tester, Strings.loseNext);
      await tester.pump();
      await tapText(tester, Strings.complete);
      await tester.pumpAndSettle();

      expect(find.text(Strings.retryCompletion), findsOneWidget);
      expect(find.text(Strings.retry), findsNothing);

      await tester.pageBack();
      await tester.pumpAndSettle();
      await tapText(tester, 'A: Plan the first release');
      await tester.pumpAndSettle();
      expect(find.text('Preserved note'), findsOneWidget);
      expect(find.text(Strings.retryCompletion), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('system back returns from detail to the list', (tester) async {
    final coordinator = SessionCoordinator();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      final closing = coordinator.dispose();
      await tester.pump();
      await closing;
    });
    final platformPops = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'SystemNavigator.pop') platformPops.add(call);
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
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
    await tapText(tester, Strings.accountA);
    await tester.pumpAndSettle();
    await tapText(tester, 'A: Plan the first release');
    await tester.pumpAndSettle();
    expect(find.text(Strings.taskDetail), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text(Strings.taskDetail), findsNothing);
    expect(find.text(Strings.taskHeading), findsOneWidget);
    expect(platformPops, isEmpty);

    // With nothing left to pop, the platform decides (Android leaves the app).
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(platformPops, hasLength(1));
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
