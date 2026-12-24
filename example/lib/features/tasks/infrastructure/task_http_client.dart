import 'task_http_api.dart';
import 'task_http_stub.dart'
    if (dart.library.io) 'task_http_io.dart'
    if (dart.library.js_interop) 'task_http_web.dart'
    as platform;

/// Opt-in transport; default demo startup makes no network requests.
TaskHttpSend createTaskHttpSend({
  Map<String, String> Function()? credentials,
}) => platform.platformTaskHttpSend(credentials ?? () => const {});
