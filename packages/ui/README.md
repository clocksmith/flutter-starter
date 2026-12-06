# ui

Flutter components using Material theme roles and app-provided strings. Has no core, account, repository, or Riverpod dependency.

- `createUiTheme`: Material 3 theme from an app-owned seed, brightness, and optional font family. Shared rounded shapes, typography hierarchy, and hover/pressed/focus states apply to buttons, fields, cards, and navigation. Apps bundle their chosen fonts.
- `UiSpacing`: replaceable layout roles via ThemeExtension (16px gap, 24px inset, 760px maximum width).
- `ContentArea`: constrained content width and semantic padding.
- `ActionButton`: app-owned pending state, disabled duplicate interaction, wrapping labels.
- `AsyncContent`: retain confirmed content during refresh and recoverable failure.
- `PageSurface`, `Section`, `ContentCard`, `ActionGroup`: shared page structure, spacing, and responsive action layout.
- `SectionHeading`, `BodyCopy`, `StatusBadge`: semantic content roles without feature decisions.
- `ActionTile`, `SecondaryAction`, `NoteInput`: reusable interactions receiving data and callbacks.

Apps provide loading, retry, failure, and button labels from their localization catalog. `AsyncContent` accepts already-mapped safe messages; it never renders an exception. `PageSurface` scrolls long content. Session gates, private navigation, and account cleanup belong to app composition (see `example/lib/app/session_gate.dart`).

## Usage

```dart
import 'package:flutter/material.dart';
import 'package:ui/ui.dart';

// Build the theme once. A theme rebuilt inside build() never equals the
// previous one, so MaterialApp would animate and rebuild the app each time.
final _theme = createUiTheme(seedColor: const Color(0xFF315B54));

class ExampleApp extends StatelessWidget {
  const ExampleApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    theme: _theme,
    home: const _ExampleHome(),
  );
}

class _ExampleHome extends StatelessWidget {
  const _ExampleHome();

  @override
  Widget build(BuildContext context) => PageSurface(
    title: 'Tasks',
    children: [
      const SectionHeading(title: 'Your workspace'),
      AsyncContent(
        loadingLabel: 'Loading tasks',
        emptyLabel: 'No tasks',
        retryLabel: 'Retry',
        content: ContentCard(
          children: [
            const BodyCopy('Review the release checklist.'),
            ActionButton(
              label: 'Complete task',
              pendingLabel: 'Saving',
              onPressed: () => showNotice(context, 'Saved.'),
            ),
          ],
        ),
      ),
    ],
  );
}
```

These components implement presentation behavior. Repositories must still coalesce duplicate commands and enforce data ownership. Run `flutter test` from this directory.
