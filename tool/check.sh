#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
flutter_bin="${FLUTTER_BIN:-flutter}"
flutter_path="$(command -v "$flutter_bin")"
dart_bin="$(dirname "$flutter_path")/dart"
# A lockfile that no longer matches the manifests fails here instead of being
# rewritten silently.
"$flutter_bin" pub get --enforce-lockfile
"$dart_bin" format --output=none --set-exit-if-changed packages example/lib example/test example/integration_test tool
"$flutter_bin" analyze --no-pub
"$dart_bin" run tool/check_boundaries.dart
"$dart_bin" test tool/test --reporter expanded
(cd packages/core && "$dart_bin" test --reporter expanded)
(cd packages/ui && "$flutter_path" test --no-pub --reporter expanded)
(cd example && "$flutter_path" test --no-pub --reporter expanded)
"$dart_bin" run tool/verify_consumer.dart "$flutter_path"
