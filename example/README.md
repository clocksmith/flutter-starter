# Task reference app

Run `flutter run` here after resolving the workspace dependencies. This app uses synthetic accounts A and B with the same task IDs. It imports only `package:core/core.dart` and `package:ui/ui.dart` from the reusable packages.

## Journey

1. Select account A and open a task.
2. Enter a completion note. A blank note disables submission.
3. Optionally select **Reject next completion**, then submit. The confirmed task stays open and the note remains editable.
4. Submit again to complete. Back returns to the same list with the confirmed state.
5. For another task, select **Lose next response** before submitting. The synthetic server commits but throws a transport failure. **Retry completion** reuses the original operation ID, ETag, and note; the server replays the recorded result.
6. Switch to B while on detail or while a read/write is pending. Old drafts, navigation, and snackbars disappear. Server work may finish for A, but cannot update B's repository.

Failure controls are bound to the selected account and injected into screens as callbacks. They are example-only scaffolding; remove them from a copied product shell. The local server keeps records across account switches. With the durable persistence plugin, committed records and replay receipts also survive reopening. Unsent drafts and pending client writes are not persisted. UI strings are centralized in `l10n/strings.dart` and currently English only; ui itself accepts arbitrary localized labels.

## Ownership

| State | Owner |
|---|---|
| Active account generation and cleanup | core SessionCoordinator |
| Concrete dependency assembly and cleanup | app/providers.dart |
| Contract-typed resource projections | features/tasks/presentation/task_providers.dart |
| Confirmed task, optimistic overlay, original retry operation | SessionTaskRepository |
| Local authority and replay records | MemoryTaskServer + TaskPersistence |
| Completion note and text controller | StatefulWidget form |
| Private route stack and snackbars | Navigator and ScaffoldMessenger inside SessionGate |

This reference uses complete task representations and one unpaginated all-tasks list. The repository merges by task revision; list and detail project the same records. Partial DTOs, deletion, filtered server queries, pagination, durable offline writes, and real HTTP authentication remain app-specific extensions requiring the architecture guide's additional contracts.

## Production adapters

Keep one composition boundary: `TemplatePlugins` in `app/plugins.dart`, supplied by `StarterRoot`. The default standalone app has no remote account, credentials, or API requests.

- **Auth:** `AuthPlugin` maps the UI's selection only to an already verified principal. The supplied `DemoAuth` has two synthetic identities; `DemoAuth(singleWorkspace: true)` uses one local identity. It is not a sign-in system. Replace the selector and account controls with the product's authenticated UI; call `SessionController.activateIdentity` after credential verification, and register credential cleanup on the session. The server authorizes every operation. `SessionIdentity` does not prove authentication.
- **Persistence:** `TaskPersistence` stores the local development ledger per account and tenant. The browser implementation uses origin-local storage; native file storage is enabled by `--dart-define=STARTER_DATA_DIR=/your/private/dev-data` (you provide a writable app-private path appropriate to the host). `--dart-define=STARTER_EPHEMERAL=true` disables persistence. The local ledger is single-writer development data, with native file replacement or one browser storage value; no multi-tab or multi-process locking, encryption, crash-durable transaction guarantee, private credential storage, or offline queue. Use an appropriate production data store instead.
- **Transport:** `HttpTaskApi` plus `createTaskHttpSend` implement the REST contract below. Supply the adapter for each verified session through `TemplatePlugins.transport` (a custom transport requires replacing DemoAuth). Native HTTP uses explicit per-request credential headers from your credential adapter; web requires same-origin and uses the browser's cookie session. The server owns CSRF, authorization and idempotency. HTTPS is required except HTTP loopback. Redirects are refused. No network connection is attempted unless the application explicitly selects this transport.
- **Recovery:** `TemplatePlugins(recovery: false)` removes only the local demo failure controls. The repository always retains safe session boundaries, deadlines, idempotent retry, and stale-response protection.

### HTTP contract

With an API directory such as `https://example.test/api/`:

| Request | Response |
|---|---|
| GET /api/tasks | JSON array of tasks |
| GET /api/tasks/:id | One task |
| POST /api/tasks/:id/complete | JSON object `{"note":"..."}`; `If-Match` carries the opaque version token and `Idempotency-Key` carries the original operation identity. Respond with the committed task. |

A task has string fields `id`, `title`, `versionToken`, `note`, a nonnegative integer `revision`, and boolean `completed`. The server resolves the account from verified credentials, never from a client-supplied account selector. Return 401/403 for authentication/authorization failures, 409/412 for conflicts, and 400/404/422 for malformed or missing resources. Transient failures are retryable with the same operation ID; the server must replay a previously committed result for that ID and reject mismatched payloads. Don't interpret opaque server validators or send them to a third-party origin.

Run `flutter test` for repository, plugin, provider, and widget checks. Run `flutter test integration_test/task_journey_test.dart -d <device-id>` for the synthetic journey on a configured device. No live backend or native secure-storage behavior is claimed by these tests.

## Visual theme

The example bundles Manrope under its [SIL Open Font License](assets/fonts/OFL.txt), uses a muted green seed, and follows the system light/dark setting. The shared ui theme supplies 14px control corners, 20px card corners, explicit interaction states, and generous touch targets. Change the app's seed and font family in `design_system/branding.dart`; ui has no font download dependency.
