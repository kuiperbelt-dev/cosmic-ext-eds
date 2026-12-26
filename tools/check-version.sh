#!/usr/bin/env bash
# Fails unless the alerts crate and debian/changelog name the same version, and, when a tag such
# as v0.1.0 is given, the tag names it too.
# Usage: tools/check-version.sh [tag]
set -euo pipefail
cd "$(dirname "$0")/.."

crate=$(sed -n 's/^version = "\(.*\)"/\1/p' cosmic-ext-alerts/Cargo.toml | head -1)
changelog=$(sed -n '1s/^[^ ]* (\([^)]*\)).*/\1/p' debian/changelog)

echo "crate $crate, changelog $changelog${1:+, tag $1}"
status=0
[ "$crate" = "$changelog" ] || { echo "cosmic-ext-alerts/Cargo.toml and debian/changelog differ"; status=1; }
if [ -n "${1:-}" ] && [ "${1#v}" != "$crate" ]; then
    echo "tag $1 does not match version $crate"
    status=1
fi
exit $status
