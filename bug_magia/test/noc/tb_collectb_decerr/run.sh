#!/usr/bin/env bash
# Usage: run.sh OLD|NEW
set -euo pipefail
Here=$(dirname "$(realpath "$0")")
exec "$Here/../common/build_floo.sh" "$Here" "${1:-NEW}"
