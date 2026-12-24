import '../domain/task.dart';

/// The version token is opaque: do not manufacture or parse it on the client.
Map<String, Object> encodeTask(Task task) => {
  'id': task.id,
  'title': task.title,
  'revision': task.revision,
  'versionToken': task.versionToken,
  'completed': task.completed,
  'note': task.note,
};

Task decodeTask(Object? value) {
  final task = (value as Map).cast<String, Object?>();
  final id = task['id'] as String;
  final title = task['title'] as String;
  final revision = task['revision'] as int;
  final token = task['versionToken'] as String;
  if (id.isEmpty || title.isEmpty || revision < 0 || token.isEmpty) {
    throw const FormatException('Invalid task record');
  }
  return Task(
    id: id,
    title: title,
    revision: revision,
    versionToken: token,
    completed: task['completed'] as bool,
    note: task['note'] as String,
  );
}
