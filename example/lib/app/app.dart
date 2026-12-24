import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/material.dart'
    show
        BuildContext,
        Widget,
        MaterialApp,
        Locale,
        Navigator,
        NavigatorState,
        NavigatorPopHandler,
        GlobalKey,
        MaterialPageRoute,
        ScaffoldMessenger;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ui/ui.dart';

import '../design_system/branding.dart';
import '../features/tasks/infrastructure/memory_task_server.dart';
import '../features/tasks/presentation/task_screens.dart';
import '../l10n/strings.dart';
import 'providers.dart';
import 'session_gate.dart';

class StarterApp extends ConsumerWidget {
  const StarterApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp(
    title: Strings.title,
    theme: appTheme(),
    darkTheme: appTheme(dark: true),
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    supportedLocales: const [Locale('en')],
    home: SessionGate(
      state: ref.watch(sessionStateProvider),
      signedOut: (_) => const _SignIn(),
      transitioning: (_) => const PageSurface(
        title: Strings.title,
        children: [BodyCopy(Strings.switching)],
      ),
      failure: (_, _) => const _SignIn(failed: true),
      ready: (_, session) => _PrivateShell(session: session),
    ),
  );
}

/// One session's private route stack and snackbars. SessionGate keys this
/// subtree by session, so a switch discards the routes with their drafts.
class _PrivateShell extends ConsumerStatefulWidget {
  const _PrivateShell({required this.session});
  final SessionHandle session;

  @override
  ConsumerState<_PrivateShell> createState() => _PrivateShellState();
}

class _PrivateShellState extends ConsumerState<_PrivateShell> {
  final _navigator = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final recovery = ref.watch(templatePluginsProvider).showFailureControls;
    // The root navigator receives system back (Android back, predictive back)
    // and has only the home route, so a nested navigator must be handed the
    // pop or back would leave the app from any pushed route.
    return NavigatorPopHandler<void>(
      onPopWithResult: (_) => unawaited(_navigator.currentState?.maybePop()),
      child: ScaffoldMessenger(
        child: Navigator(
          key: _navigator,
          onGenerateRoute: (settings) => MaterialPageRoute<void>(
            settings: settings,
            builder: (context) => TaskListScreen(
              session: session,
              actions: _AccountActions(session: session),
              openTask: (id) => unawaited(
                Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (context) => TaskDetailScreen(
                      session: session,
                      taskId: id,
                      actions: _AccountActions(session: session),
                      rejectNext: recovery
                          ? () => _simulate(context, CompletionBehavior.reject)
                          : null,
                      loseNext: recovery
                          ? () => _simulate(
                              context,
                              CompletionBehavior.loseResponse,
                            )
                          : null,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _simulate(BuildContext context, CompletionBehavior behavior) {
    final session = widget.session;
    if (!mounted || !session.isActive) return;
    ref
        .read(memoryServerProvider)
        .simulateNextCompletion(session.key.identity, behavior);
    showNotice(context, Strings.failureArmed);
  }
}

class _AccountActions extends ConsumerWidget {
  const _AccountActions({required this.session});
  final SessionHandle session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(templatePluginsProvider).auth;
    final other = session.key.identity.accountId == 'A' ? 'B' : 'A';
    return ActionGroup(
      children: [
        if (!auth.singleWorkspace)
          SecondaryAction(
            label: other == 'A' ? Strings.accountA : Strings.accountB,
            onPressed: () => unawaited(
              ref.read(sessionStateProvider.notifier).activate(other),
            ),
          ),
        SecondaryAction(
          label: auth.singleWorkspace
              ? Strings.closeWorkspace
              : Strings.signOut,
          onPressed: () =>
              unawaited(ref.read(sessionStateProvider.notifier).signOut()),
        ),
      ],
    );
  }
}

class _SignIn extends ConsumerWidget {
  const _SignIn({this.failed = false});
  final bool failed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(templatePluginsProvider).auth;
    return PageSurface(
      title: Strings.title,
      children: [
        const SectionHeading(
          title: Strings.welcome,
          description: Strings.welcomeDetail,
        ),
        ContentCard(
          children: [
            SectionHeading(
              title: auth.singleWorkspace
                  ? Strings.workspace
                  : Strings.chooseAccount,
            ),
            BodyCopy(
              failed
                  ? Strings.sessionFailure
                  : auth.singleWorkspace
                  ? Strings.localDemo
                  : Strings.demo,
            ),
            ActionButton(
              label: auth.singleWorkspace
                  ? Strings.openWorkspace
                  : Strings.accountA,
              pendingLabel: Strings.switching,
              onPressed: () => unawaited(
                ref.read(sessionStateProvider.notifier).activate('A'),
              ),
            ),
            if (!auth.singleWorkspace)
              SecondaryAction(
                label: Strings.accountB,
                onPressed: () => unawaited(
                  ref.read(sessionStateProvider.notifier).activate('B'),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
