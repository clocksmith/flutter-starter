# Flutter starter

Build reusable packages named `core` and `ui`, plus a runnable example that consumes only their public APIs. Use `x_core` and `x_ui` only if a namespace becomes necessary.

## Architecture

- Follow the ownership and lifecycle rules in the [architecture contract](docs/architecture.md).
- `packages/core` is pure Dart: session lifecycle, typed failures, and safe diagnostics. It imports no Flutter, Riverpod, transport client, or app feature.
- `packages/ui` contains Flutter components, layout, and accessibility. Apps supply localized text, themes, routes, and feature behavior.
- The example owns task models, repository reconciliation, replaceable auth/persistence/transport/recovery plugins, Riverpod composition, session gates, and navigation. Keep capability selection in `app/plugins.dart`; never make a fake identity authorize HTTP.
- One root ProviderScope; session generations isolate accounts, late work, effects, and local drafts.
- Never put credentials or user payloads in diagnostics; use synthetic data in the example.
- Add abstractions only when a consumer exercises them; no generic CRUD framework.

## Validation

- `tool/architecture.json` defines checked ownership; [the architecture contract](docs/architecture.md) owns the component map and lifecycle rules.
- Run the touched package's tests (`dart test` in `packages/core`, `flutter test` in `packages/ui` or `example`); reserve the full `tool/check.sh` for releases and cross-package or `tool/` changes.
- Before every commit, also run `dart format` on the files you touched and `flutter analyze` from the repository root, and commit `pubspec.lock` when a manifest changes. CI runs `tool/check.sh`, which stops at the first unformatted file or stale lockfile and then runs no tests.
- Use the Flutter in `.flutter-version`. If no Flutter is on PATH, say the checks did not run; do not report them as passed.
- Add meaningful tests for lifecycle races, stale responses, cleanup, and component interaction.
- Keep documentation explicit about fake authentication, local development persistence limits, authenticated HTTP adapter requirements, and device validation.
- Do not publish packages, create remote repositories, or deploy without user direction.

## Workflow

Preserve unrelated files. Use plain language and no emojis. Do not predict implementation timelines.
