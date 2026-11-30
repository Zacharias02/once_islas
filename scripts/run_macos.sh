#!/usr/bin/env bash
# Run the game on macOS. Set FLUTTER=/path/to/flutter to pick the SDK.
set -euo pipefail
cd "$(dirname "$0")/.."
FLUTTER="${FLUTTER:-flutter}"
"$FLUTTER" pub get
exec "$FLUTTER" run -d macos "$@"
