# Flutter production template

A reusable application template, not an empty scaffold. Reusable packages named **core** and **ui**, with a task example that consumes their public APIs.

The project targets Flutter **3.47.5 stable**, Dart **3.13.4**, and Riverpod **3.4.3** in the example. `.flutter-version` records the Flutter pin; `pubspec.lock` records dependency resolution. Set your Flutter version manager or CI to this pin.

| Location | Owns |
|---|---|
| `packages/core` | Pure Dart session lifecycle, revocable session handles, typed failures, safe diagnostics |
| `packages/ui` | Theme, layout, accessible controls, loading/error surfaces, and interaction states |
| `example` | App bootstrap, Riverpod composition, task models, repository reconciliation, synthetic backend, routes, local drafts |
| `tool` | Formatting, analysis, boundary checks, tests, independent consumer verification |

Neither package requires Riverpod. The example demonstrates one root ProviderScope and explicit session dependencies. Task caches, optimistic completion, idempotency, and conflict rules belong to the example feature.

## Composition plugins

Replace or disable these at `example/lib/app/plugins.dart` / `StarterRoot(plugins: …)`; keep the same domain and UI.

| Plugin | Included reference | Replace or disable |
|---|---|---|
| Auth | Synthetic account A/B selector and revocable sessions | `DemoAuth(singleWorkspace: true)` removes account switching without removing the local session lifetime. For production replace `AuthPlugin` and the sign-in UI; only a verified principal activates the session. |
| Persistence | Account/tenant-scoped demo task ledger and idempotency receipts | Browser local storage by default; native uses an explicit private development directory. `STARTER_EPHEMERAL=true` disables durable storage. Inject `TaskPersistence` to use another store. |
| Transport | Local task server with the same `TaskApi` contract as network transport | Supply an authenticated, account-bound `HttpTaskApi` or your own adapter. The template default makes no network requests; explicitly supplied transport rejects demo auth. |
| Recovery | Retry, optimistic write reconciliation, and session cleanup; deterministic failure controls | Set `recovery: false` to hide the failure simulation controls. Correctness guarantees remain active. |

Browser demo data persists across reload. For native development choose a writable app-private directory with `flutter run --dart-define=STARTER_DATA_DIR=/your/private/dev-data`; without a directory the local ledger is in memory. No demo storage is secure or multi-writer. Do not enter real personal data or credentials.

The [plugin contract and HTTP wire format](example/README.md#production-adapters) identify what is included and what the product must supply.

**Validation status:** the new plugin code and regression fixtures require a fresh full check on the pinned Flutter 3.47.5 SDK. The previous installation was lost on restart; no new test, analysis, formatting, lockfile resolution, or device result is claimed.

## Run and verify

Put Flutter 3.47.5 on PATH, then:

```sh
git clone https://github.com/clocksmith/flutter-starter.git flutter_starter
cd flutter_starter
bash tool/check.sh
cd example
flutter run
```

Alternatively, pass an installed SDK to the checks:

```sh
FLUTTER_BIN=/path/to/flutter/bin/flutter bash tool/check.sh
```

The example includes Android, iOS, and web runners. Select a configured device with `flutter run -d <device-id>`. Native builds need the corresponding Android or Xcode toolchain. `flutter build web` provides a separate application compilation check.

Run the device journey against the synthetic backend:

```sh
cd example
flutter test integration_test/task_journey_test.dart -d <device-id>
```

Unit and widget tests do not establish device, platform secure-storage, backup, or real-server behavior.

## Consume from another app

Keep this checkout nearby and add path dependencies to the consuming app's `pubspec.yaml`:

```yaml
dependencies:
  core:
    path: ../flutter_starter/packages/core
  ui:
    path: ../flutter_starter/packages/ui
```

Use public imports:

```dart
import 'package:core/core.dart';
import 'package:ui/ui.dart';
```

An app supplies localized labels, branding through its design-system boundary, routes, authentication, and data adapters. It can use core without Flutter or ui with a different state-management choice. Copy the example shell when starting a new app; retain dependencies on the packages so fixes can be adopted together.

`tool/verify_consumer.dart` copies only package manifests and public library trees into a temporary directory, removes workspace resolution from those exported copies, and runs a separate app test. It proves the packages do not need the example or the workspace to execute. Local path consumption is the supported distribution in this first version. No packages have been published; generic names may require the permitted `x_core` / `x_ui` namespace before registry publication. The ui package has no core dependency; each package can be consumed independently.

## Build a new feature in this order

1. Define the journey, resource identity, failures, and transport contract.
2. Implement the feature's domain models and repository interface.
3. Build the repository against a controllable fake adapter and test its merge rules.
4. Create session-dependent providers and keep workflow state separate from resource authority.
5. Build screens with ui components; supply app labels and branding.
6. Replace the fake adapter with a tested real adapter, then run the device journey.

Use cases are optional. Extract shared logic only after a second consumer needs the same behavior. Avoid a generic CRUD base repository: each feature must define its concurrency, authorization, and reconciliation contract.

## Session contract

`SessionCoordinator.activate` and `signOut` immediately revoke the old `SessionHandle`. Cleanup is serialized before another session is exposed. Even a new sign-in to the same account gets a distinct key. Register resource cleanup with `session.registerCleanup`; cleanup must be idempotent. Failed cleanup keeps the app out of private content and can be retried by a subsequent transition.

Use `SessionHandle.requireActive()` after each asynchronous boundary before publishing or changing local data. Guard credential refresh, storage writes, late 401 handling, navigation, and snackbars too. Register credentials and subscriptions with the appropriate session owner. A session handle is a client lifecycle capability, not proof of server authorization, and revocation does not cancel a command already sent to a server.

The example composition's `SessionGate` keys the private subtree by the full session key. Put private Navigators and ScaffoldMessengers inside it, and wrap each nested Navigator in `NavigatorPopHandler` so system back pops its routes instead of leaving the app. Providers must watch the session or its repository and refuse retained values from a different session. App shutdown must await coordinator cleanup when its lifecycle allows it; widget disposal can only initiate asynchronous cleanup.

## Data and diagnostics

The example can persist committed synthetic task data and server-side replay receipts through its local persistence plugin. It does not persist unsent drafts, client pending writes, credentials, or sign-in sessions. Authentication is a synthetic A/B switch. Core intentionally does not choose a credential plugin or database for consumers. Production apps must implement real authentication, secure credential handling, authorization, retention, backups, and durable offline queues appropriate to their product.

`Diagnostics` accepts fixed operation/outcome enums, a failure category, and a duration. It accepts no text, IDs, bodies, or exception objects. `AppFailure.cause` may be retained for local debugging but is excluded from its string representation and diagnostic events. A failing diagnostic sink does not fail a user action. These protections apply only to calls using this API; configure HTTP loggers and crash SDKs separately.

## Reference

The enforced ownership and lifecycle rules live in the [architecture contract](docs/architecture.md); broader mobile design notes live in [the design guide](docs/guide.md). Package public APIs are intentionally small. See the package READMEs and [example README](example/README.md) for customization and the concrete journey.

## Architecture checks

`tool/architecture.json` defines allowed layer edges, public package entries,
framework lifecycle imports, and visual/device ownership. The checker parses
imports, exports, conditional alternatives, and parts, rejects cycles and unknown
source locations, and has negative regression fixtures. Keep new business
operations behind domain contracts and new device plugins in infrastructure.
See the [enforced ownership contract](docs/architecture.md#enforced-ownership-in-this-repository)
for exact scope and limitations.

`SessionGate` lives in app composition at `example/lib/app/session_gate.dart`,
keeping `packages/ui` independent of session state. Task screens bind
contract-typed providers to reusable components. App composition supplies
repository implementations, navigation, and optional demo controls.

## Validation

Run `tool/check.sh` and `cd example && flutter build web` on the pinned SDK.
The checks include architecture violation fixtures, session and account isolation,
repository races and retries, keyboard/semantic interaction, narrow layouts with
large text, and independent package consumption. See [GitHub Actions](https://github.com/clocksmith/flutter-starter/actions)
for revision-specific results. Android/iOS runners and the synthetic device
journey are included; passing these checks does not qualify native-device or
production-server behavior.

## License

[MIT](LICENSE).
