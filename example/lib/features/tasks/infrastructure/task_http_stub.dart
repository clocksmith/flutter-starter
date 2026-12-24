import 'task_http_api.dart';

TaskHttpSend platformTaskHttpSend(Map<String, String> Function() credentials) =>
    (_) async => throw UnsupportedError('No networking adapter for this host');
