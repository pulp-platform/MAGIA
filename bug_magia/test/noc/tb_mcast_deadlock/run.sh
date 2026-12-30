#!/usr/bin/env bash
# Usage: run.sh [OLD|NEW]; no fix exists: concurrent multicasts must hang, serialized ones must pass
set -euo pipefail
Here=$(dirname "$(realpath "$0")")
"$Here/../common/build_floo.sh" "$Here" "${1:-NEW}"
"$Here/obj_${1:-NEW}/Vtb" +serial | grep -v '^- '
