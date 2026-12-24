import 'dart:js_interop';

import 'task_http_api.dart';

@JS('fetch')
external JSPromise<_Response> _fetch(String url, _Options options);

extension type _Options._(JSObject _) implements JSObject {
  external factory _Options({
    required String method,
    required JSObject headers,
    required String credentials,
    required String redirect,
    String? body,
    required JSObject signal,
  });
}

@JS('AbortController')
extension type _AbortController._(JSObject _) implements JSObject {
  external _AbortController();
  external JSObject get signal;
  external void abort();
}

extension type _Response(JSObject _) implements JSObject {
  external int get status;
  external JSPromise<JSString> text();
}

/// Same-origin cookie transport. The backend must enforce CSRF, session
/// authorization and idempotency; this client never sends an account selector.
TaskHttpSend platformTaskHttpSend(Map<String, String> Function() credentials) =>
    (request) async {
      if (request.uri.origin != Uri.base.origin) {
        throw ArgumentError('Use a same-origin API on the web');
      }
      final controller = _AbortController();
      Future<TaskHttpResponse> run() async {
        final response = await _fetch(
          request.uri.toString(),
          _Options(
            method: request.method,
            headers: {...credentials(), ...request.headers}.jsify() as JSObject,
            credentials: 'same-origin',
            redirect: 'error',
            body: request.body,
            signal: controller.signal,
          ),
        ).toDart;
        return TaskHttpResponse(
          response.status,
          (await response.text().toDart).toDart,
        );
      }

      try {
        return await run().timeout(const Duration(seconds: 10));
      } finally {
        controller.abort();
      }
    };
