#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

bash "$ROOT_DIR/scripts/build-app.sh"
cp -a "$ROOT_DIR/.build/Pomo.app" ~/Applications
open ~/Applications/Pomo.app
