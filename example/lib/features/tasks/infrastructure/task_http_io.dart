import 'dart:convert';
import 'dart:io';

import 'task_http_api.dart';

/// Native networking adapter. Bind authorization in the supplied header
/// function; never log or persist its output. One client per request keeps
/// teardown simple for the reference. A production adapter may pool clients.
TaskHttpSend platformTaskHttpSend(Map<String, String> Function() credentials) =>
    (request) async {
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 10);
      Future<TaskHttpResponse> run() async {
        final outgoing = await client.openUrl(request.method, request.uri);
        outgoing.followRedirects = false;
        for (final entry in {...credentials(), ...request.headers}.entries) {
          outgoing.headers.set(entry.key, entry.value);
        }
        // Not `write`, which encodes as Latin-1 and fails on other characters.
        if (request.body case final body?) outgoing.add(utf8.encode(body));
        final response = await outgoing.close();
        return TaskHttpResponse(
          response.statusCode,
          await utf8.decoder.bind(response).join(),
        );
      }

      try {
        return await run().timeout(const Duration(seconds: 10));
      } finally {
        client.close(force: true);
      }
    };
