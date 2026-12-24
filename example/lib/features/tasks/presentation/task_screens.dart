import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        Widget,
        VoidCallback,
        ValueChanged,
        ValueKey,
        StatefulWidget,
        State,
        TextEditingController;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ui/ui.dart';

import '../../../l10n/strings.dart';
import '../domain/task.dart';
import 'task_providers.dart';

class TaskListScreen extends ConsumerWidget {
  const TaskListScreen({
    super.key,
    required this.session,
    required this.actions,
    required this.openTask,
  });
  final SessionHandle session;
  final Widget actions;
  final ValueChanged<String> openTask;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(taskListProvider);
    final value = async.asData?.value;
    final data = value?.sessionKey == session.key ? value : null;
    final error =
        data?.failure ?? (async.hasError ? FailureKind.unexpected : null);
    final isLoading = data == null
        ? (async.isLoading || !async.hasError)
        : (data.loading || (!data.loaded && data.failure == null));
    void triggerRefresh() => unawaited(
      _ignoreFailure(ref.read(taskRepositoryProvider)?.refreshList()),
    );
    return PageSurface(
      title: Strings.tasks,
      children: [
        const SectionHeading(
          title: Strings.taskHeading,
          eyebrow: Strings.workspace,
          description: Strings.taskSubtitle,
        ),
        actions,
        SecondaryAction(
          label: Strings.refresh,
          onPressed: isLoading ? null : triggerRefresh,
        ),
        AsyncContent(
          loadingLabel: Strings.loading,
          emptyLabel: Strings.empty,
          retryLabel: Strings.retry,
          loading: isLoading,
          errorMessage: error == null
              ? null
              : Strings.loadFailure(error, isList: true),
          onRetry: triggerRefresh,
          content: data == null || data.tasks.isEmpty
              ? null
              : Section(
                  children: [
                    for (final resource in data.tasks)
                      if (resource.task case final task?)
                        ActionTile(
                          title: task.title,
                          highlighted: task.completed,
                          status: _status(resource),
                          onPressed: () => openTask(task.id),
                        ),
                  ],
                ),
        ),
      ],
    );
  }
}

class TaskDetailScreen extends ConsumerWidget {
  const TaskDetailScreen({
    super.key,
    required this.session,
    required this.taskId,
    required this.actions,
    this.rejectNext,
    this.loseNext,
  });
  final SessionHandle session;
  final String taskId;
  final Widget actions;
  final VoidCallback? rejectNext;
  final VoidCallback? loseNext;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(taskProvider(taskId));
    final value = async.asData?.value;
    final data = value?.sessionKey == session.key ? value : null;
    final readError =
        data?.readFailure ?? (async.hasError ? FailureKind.unexpected : null);
    final isLoading = data == null
        ? (async.isLoading || !async.hasError)
        : (data.loading || (data.task == null && readError == null));
    void triggerRefresh() => unawaited(
      _ignoreFailure(ref.read(taskRepositoryProvider)?.refresh(taskId)),
    );
    return PageSurface(
      title: Strings.taskDetail,
      children: [
        actions,
        SecondaryAction(
          label: Strings.refresh,
          onPressed: isLoading ? null : triggerRefresh,
        ),
        AsyncContent(
          loadingLabel: Strings.detailLoading,
          emptyLabel: Strings.detailEmpty,
          retryLabel: Strings.retry,
          loading: isLoading,
          errorMessage: readError == null
              ? null
              : Strings.loadFailure(readError),
          onRetry: triggerRefresh,
          content: data?.task == null
              ? null
              : _TaskForm(
                  key: ValueKey(taskId),
                  resource: data!,
                  rejectNext: rejectNext,
                  loseNext: loseNext,
                  submit: (note) async {
                    final repository = ref.read(taskRepositoryProvider);
                    if (repository == null || !session.isActive) return;
                    try {
                      if (data.needsRetry) {
                        await repository.retryCompletion(taskId);
                      } else {
                        await repository.complete(taskId, note);
                      }
                    } on AppFailure {
                      // Repository state owns recovery; the form retains its draft.
                    }
                  },
                ),
        ),
      ],
    );
  }
}

class _TaskForm extends StatefulWidget {
  const _TaskForm({
    super.key,
    required this.resource,
    required this.submit,
    this.rejectNext,
    this.loseNext,
  });
  final TaskResource resource;
  final Future<void> Function(String) submit;
  final VoidCallback? rejectNext;
  final VoidCallback? loseNext;

  @override
  State<_TaskForm> createState() => _TaskFormState();
}

class _TaskFormState extends State<_TaskForm> {
  final input = TextEditingController();
  TaskResource get resource => widget.resource;
  VoidCallback? get rejectNext => widget.rejectNext;
  VoidCallback? get loseNext => widget.loseNext;

  @override
  void initState() {
    super.initState();
    _restorePendingNote();
    input.addListener(_draftChanged);
  }

  void _draftChanged() => setState(() {});

  @override
  void didUpdateWidget(covariant _TaskForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.resource.pending != resource.pending ||
        oldWidget.resource.needsRetry != resource.needsRetry ||
        oldWidget.resource.pendingNote != resource.pendingNote) {
      input.removeListener(_draftChanged);
      _restorePendingNote();
      input.addListener(_draftChanged);
    }
  }

  void _restorePendingNote() {
    final pendingNote = resource.pendingNote;
    if ((resource.pending || resource.needsRetry) &&
        pendingNote != null &&
        input.text != pendingNote) {
      input.text = pendingNote;
    }
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final task = resource.task!;
    final locked = resource.pending || resource.needsRetry;
    final settled = task.completed && !resource.pending && !resource.needsRetry;
    return Section(
      children: [
        _status(resource),
        SectionHeading(title: task.title),
        if (settled) ...[
          ContentCard(children: [BodyCopy(task.note)]),
          if (resource.failure case final failure?)
            BodyCopy(Strings.failure(failure)),
        ] else ...[
          NoteInput(
            controller: input,
            label: Strings.note,
            hint: Strings.noteHint,
            readOnly: locked,
            errorText: resource.failure == null
                ? null
                : Strings.failure(resource.failure!),
          ),
          ActionButton(
            label: resource.needsRetry
                ? Strings.retryCompletion
                : Strings.complete,
            pendingLabel: Strings.saving,
            pending: resource.pending,
            onPressed: input.text.trim().isEmpty && !resource.needsRetry
                ? null
                : () => unawaited(widget.submit(input.text)),
          ),
          if (rejectNext != null || loseNext != null) ...[
            const BodyCopy(Strings.simulations),
            ActionGroup(
              children: [
                if (rejectNext != null)
                  SecondaryAction(
                    label: Strings.rejectNext,
                    onPressed: resource.pending ? null : rejectNext,
                  ),
                if (loseNext != null)
                  SecondaryAction(
                    label: Strings.loseNext,
                    onPressed: resource.pending ? null : loseNext,
                  ),
              ],
            ),
          ],
        ],
      ],
    );
  }
}

Future<void> _ignoreFailure(Future<void>? future) async {
  if (future == null) return;
  try {
    await future;
  } on AppFailure {
    // Repository snapshots surface failure and session-expiry states.
  }
}

Widget _status(TaskResource resource) => StatusBadge(
  label: resource.pending
      ? Strings.pending
      : resource.task?.completed == true
      ? Strings.completed
      : Strings.open,
  highlighted: resource.task?.completed ?? false,
);
