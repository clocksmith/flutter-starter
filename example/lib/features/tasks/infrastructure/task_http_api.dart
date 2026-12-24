import 'dart:convert';

import 'package:core/core.dart';

import '../domain/task.dart';
import 'task_api.dart';
import 'task_codec.dart';

final class TaskHttpRequest {
  const TaskHttpRequest(this.method, this.uri, this.headers, {this.body});
  final String method;
  final Uri uri;
  final Map<String, String> headers;
  final String? body;
}

final class TaskHttpResponse {
  const TaskHttpResponse(this.status, this.body);
  final int status;
  final String body;
}

typedef TaskHttpSend = Future<TaskHttpResponse> Function(
  TaskHttpRequest request,
);

/// Use a verified, account-bound client to send these requests. The server
/// resolves the principal from its credentials, never from a client account ID.
final class HttpTaskApi implements TaskApi {
  HttpTaskApi({required this.baseUri, required this.send}) {
    final loopback = const [
      'localhost',
      '127.0.0.1',
      '::1',
    ].contains(baseUri.host);
    if (!(baseUri.scheme == 'https' ||
            (baseUri.scheme == 'http' && loopback)) ||
        !baseUri.hasAuthority ||
        baseUri.host.isEmpty ||
        baseUri.userInfo.isNotEmpty ||
        baseUri.hasQuery ||
        baseUri.hasFragment ||
        !baseUri.path.endsWith('/')) {
      throw ArgumentError('Use an HTTPS API directory (HTTP loopback only)');
    }
  }

  final Uri baseUri;
  final TaskHttpSend send;

  Future<Object?> _request(
    String method,
    String path, {
    Map<String, String> headers = const {},
    String? body,
  }) async {
    try {
      final response = await send(
        TaskHttpRequest(method, baseUri.resolve(path), {
          'Accept': 'application/json',
          ...headers,
        }, body: body),
      );
      if (response.status < 200 || response.status >= 300) {
        throw AppFailure(switch (response.status) {
          401 => FailureKind.unauthenticated,
          403 => FailureKind.forbidden,
          409 || 412 => FailureKind.conflict,
          400 || 404 || 422 => FailureKind.validation,
          408 || 429 => FailureKind.unavailable,
          >= 500 => FailureKind.unavailable,
          _ => FailureKind.unexpected,
        });
      }
      return jsonDecode(response.body);
    } on AppFailure {
      rethrow;
    } catch (_) {
      // Network errors and uncertain mutation responses are retryable; do not
      // include raw server responses, URLs, credentials, or user notes.
      throw const AppFailure(FailureKind.unavailable);
    }
  }

  Task _decode(Object? data, String? id) {
    try {
      final task = decodeTask(data);
      if (id != null && task.id != id) {
        throw const FormatException('Resource identity mismatch');
      }
      return task;
    } catch (_) {
      throw const AppFailure(FailureKind.unexpected);
    }
  }

  String _taskPath(String id) {
    if (id.isEmpty || id == '.' || id == '..') {
      throw const AppFailure(FailureKind.validation);
    }
    return 'tasks/${Uri.encodeComponent(id)}';
  }

  @override
  Future<List<Task>> list() async {
    final data = await _request('GET', 'tasks');
    if (data is! List) throw const AppFailure(FailureKind.unexpected);
    final tasks = data.map((row) => _decode(row, null)).toList();
    if (tasks.map((task) => task.id).toSet().length != tasks.length) {
      throw const AppFailure(FailureKind.unexpected);
    }
    return tasks;
  }

  @override
  Future<Task> read(String id) async =>
      _decode(await _request('GET', _taskPath(id)), id);

  @override
  Future<Task> complete(
    String id, {
    required String note,
    required String etag,
    required String operationId,
  }) async {
    final data = await _request(
      'POST',
      '${_taskPath(id)}/complete',
      headers: {
        'Content-Type': 'application/json',
        'If-Match': etag,
        'Idempotency-Key': operationId,
      },
      body: jsonEncode({'note': note}),
    );
    final result = _decode(data, id);
    if (!result.completed || result.note != note) {
      throw const AppFailure(FailureKind.unexpected);
    }
    return result;
  }
}
