# Architecture contract

**Status:** Canonical ownership and lifecycle contract for this starter. The task
reference includes synthetic accounts, local transport with swappable persistence, and a separately opt-in HTTP adapter. The
broader production capabilities described in the [design guide](guide.md)
require their own adapters and device evidence; they are not implied by the
starter's tests.

## Enforced ownership in this repository

| Boundary | Current path | Allowed responsibility |
|---|---|---|
| Domain | `example/lib/features/*/domain/` | Pure Dart models and repository contracts |
| Application, when needed | `example/lib/features/*/application/`, `example/lib/application/` | Business operations over domain contracts, never concrete adapters |
| Infrastructure | `example/lib/features/*/infrastructure/`, `example/lib/infrastructure/` | API adapters, persistence/device access, repository reconciliation |
| Presentation | `example/lib/features/*/presentation/` | Contract-typed state projections, local drafts, and callbacks into ui components |
| Composition | `example/lib/app/`, `example/lib/main.dart` | Provider overrides, concrete adapter assembly, routes, session gates |
| Design system | `packages/ui/`, `example/lib/design_system/` | Visual components, layout, tokens, interaction and accessibility; app branding |
| Shared domain utilities | `packages/core/` | Pure Dart sessions, failures, diagnostics, request deadlines, whole-snapshot read gate |
| Localization | `example/lib/l10n/` | Labels and safe failure-to-text mapping |

The root `AGENTS.md` links this component map; leaf directories do not repeat
the same architecture and verification instructions. The current task flow needs no
application use-case class: presentation invokes the repository contract and
infrastructure owns reconciliation. Add orchestration only when a business rule
requires it.

`tool/architecture.json` is the machine-readable dependency policy.
`tool/check_boundaries.dart` parses Dart syntax and checks every import, export,
conditional alternative, and part across the production source roots. It rejects
unclassified paths, missing local dependencies, cross-feature coupling,
cross-package internal access (including relative paths), and dependency cycles.
Workspace manifests must match the checked roots; core and ui runtime
dependencies must match their allowed external packages.
External packages are explicitly allowlisted per owner; new transport or device
plugins require an infrastructure policy entry. Part files must retain their
owner. Source symlinks are rejected rather than silently skipped.

Presentation imports Flutter only with a narrow `show` list of lifecycle types.
Composition has a separate list for navigation and app bootstrap. Visual symbols
and indirect device APIs such as `Clipboard` are checked in parsed code, including
prefixed references. External framework re-exports are rejected. These are
syntactic, deterministic policy checks, not a security sandbox or a proof that
arbitrary business logic belongs in the correct layer. Review still owns business
meaning; behavior tests own observable correctness. Do not add exemptions to
accommodate misplaced code.

All app-specific plugin choices live in one `TemplatePlugins` composition object. Auth supplies a verified identity (the included DemoAuth is synthetic only), persistence supplies an account/tenant-scoped development ledger, transport supplies a `TaskApi`, and recovery toggles only demo failure controls. Session revocation, deadlines and safe retry are mandatory. See [production adapters](../example/README.md#production-adapters).

The reusable ui package has no core, account, repository, or provider dependency.
`SessionGate` belongs to `example/lib/app/session_gate.dart`; applications copy
that composition boundary instead of importing it from ui. Task screens
receive navigation and optional demo controls as callbacks. Their
`taskRepositoryProvider` exposes `TaskRepository`, and app composition creates,
registers, and closes the concrete implementation. Fake failure controls are
account-bound so an action for one account cannot affect another account's next
request.

`tool/` owns deterministic architecture enforcement, its negative fixtures and
the validation command. Change `tool/architecture.json` and this contract together
when deliberately moving a boundary; do not exempt violations to make CI green.

Run `bash tool/check.sh` for formatting, analysis, architecture checks and their
negative fixtures, core/UI/example behavior tests, and an independent consumer.
CI additionally compiles the example for web. Account replacement, late results,
draft disposal, keyboard actions, semantics, narrow layouts, and enlarged text
are regression targets. Native-device runs remain a separate acceptance step.

## Lifecycle rules with regression tests

Each of these was a defect in this starter and now has a test. Keep them when
copying the example shell.

- **System back reaches the session's navigator.** The private `Navigator` is
  nested under `MaterialApp.home`, so the root navigator, which holds one
  route, receives Android back and predictive back. `_PrivateShell` in
  `example/lib/app/app.dart` wraps the nested navigator in
  `NavigatorPopHandler`; without it, back leaves the app from any pushed route.
- **Build each `ThemeData` once.** `createUiTheme` returns a theme that never
  equals a rebuilt copy, and `MaterialApp` animates to any unequal theme. Hold
  the result in a `final` (see `example/lib/design_system/branding.dart`), never
  call it inside `build`.
- **Session listeners may start transitions.** A `watch()` listener, including
  a Riverpod `ref.listen` on session state, can call `activate` or `signOut`
  while a state is being delivered; states still arrive in order.
- **A failed `prepare` releases what it registered.** Cleanups registered on
  the handle run before `activate` reports the failure. Register each resource
  as soon as it is opened so a later step that throws cannot strand it.
- **`SessionCoordinator.dispose` can be retried** after a cleanup failure; the
  retry runs only the cleanups that failed.

The design rationale behind these rules and broader app architecture notes live
in the [design guide](guide.md). This file is the enforced contract; the guide
does not add rules.
