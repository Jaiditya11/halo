#!/bin/zsh
# Build Halo, install it as /Applications/Halo.app (the only copy), and launch it.
#   ./scripts/run.sh          build + install + launch
#   ./scripts/run.sh stop     quit Halo
set -euo pipefail
cd "$(dirname "$0")/.."

quit_halo() {
  pkill -x Halo 2>/dev/null || true
  for _ in {1..50}; do pgrep -x Halo >/dev/null || return 0; sleep 0.1; done
  pkill -9 -x Halo 2>/dev/null || true
}

if [[ "${1:-}" == "stop" ]]; then quit_halo; echo "Halo stopped"; exit 0; fi

./scripts/build-app.sh
quit_halo
rm -rf /Applications/Halo.app
ditto build/Halo.app /Applications/Halo.app
open /Applications/Halo.app
echo "Running /Applications/Halo.app"
