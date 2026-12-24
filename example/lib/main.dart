import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart'
    show BuildContext, Widget, StatefulWidget, State, runApp;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'app/plugins.dart';
import 'app/providers.dart';
import 'features/tasks/infrastructure/task_persistence_platform.dart';

void main() => runApp(
  StarterRoot(plugins: TemplatePlugins(persistence: demoPersistence())),
);

class StarterRoot extends StatefulWidget {
  const StarterRoot({super.key, this.plugins = const TemplatePlugins()});

  final TemplatePlugins plugins;

  @override
  State<StarterRoot> createState() => _StarterRootState();
}

/// Owns the external coordinator, including its asynchronous shutdown.
class _StarterRootState extends State<StarterRoot> {
  final coordinator = SessionCoordinator();

  @override
  void dispose() {
    unawaited(coordinator.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ProviderScope(
    overrides: [
      sessionCoordinatorProvider.overrideWithValue(coordinator),
      templatePluginsProvider.overrideWithValue(widget.plugins),
      taskRepositoryProvider.overrideWith(createTaskRepository),
    ],
    child: const StarterApp(),
  );
}
