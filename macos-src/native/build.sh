#!/bin/bash
# Compatibility wrapper: the maintained app lives in ../standalone.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
exec "$here/../standalone/build.sh" "$@"
