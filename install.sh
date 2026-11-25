#!/bin/bash
# One-file installer: build, install LaunchAgent, start.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
CTL="$ROOT/scripts/ctl.sh"
[ -f "$CTL" ] || CTL="$ROOT/ctl.sh"
exec "$CTL" install
