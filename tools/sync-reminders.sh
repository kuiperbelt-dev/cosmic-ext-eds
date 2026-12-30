#!/usr/bin/env bash
# Refreshes vendor/reminders-core, the alert service's copy of Listastic's task model, from the Listastic
# checkout beside this repository. The copy is never edited by hand: change the source, commit there, run this.
#
#   tools/sync-reminders.sh [COMMIT]   copy COMMIT (default: HEAD) and record it in vendor/README.md
#   tools/sync-reminders.sh --check    fail when the copy differs from the commit recorded there
#
# LISTASTIC_REPO names the checkout; by default the folder beside this one. A missing checkout or commit is
# a failure in both modes.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
LISTASTIC_REPO=${LISTASTIC_REPO:-../cosmic-ext-listastic}

die() { echo "sync-reminders: $*" >&2; exit 1; }

mode=sync
if [ "${1:-}" = --check ]; then
    mode=check
    want=$(sed -n 's/^Source commit: cosmic-ext-listastic //p' vendor/README.md)
    [ -n "$want" ] || die "vendor/README.md names no commit"
else
    want=${1:-HEAD}
fi
commit=$(git -C "$LISTASTIC_REPO" rev-parse --verify -q "$want^{commit}") || die "no commit $want at $LISTASTIC_REPO"

stage=$(mktemp -d)
trap 'rm -rf "${stage:?}"' EXIT
mkdir "$stage/reminders-core"
git -C "$LISTASTIC_REPO" archive "$commit:crates/reminders-core" | tar -x -C "$stage/reminders-core"
git -C "$LISTASTIC_REPO" show "$commit:LICENSE" > "$stage/reminders-core/LICENSE"

if [ "$mode" = check ]; then
    diff -r "$stage/reminders-core" vendor/reminders-core >&2 ||
        die "vendor/reminders-core does not match $commit; run tools/sync-reminders.sh"
    echo "vendor/reminders-core matches $commit"
    exit 0
fi

rm -rf vendor/reminders-core
mkdir -p vendor
cp -a "$stage/reminders-core" vendor/
cat > vendor/README.md <<EOF2
# Code carried in this repository

Do not edit \`reminders-core/\` here. It is a copy of Listastic's task model, iCalendar tasks, kept fields
and followed series (GPL-3.0-or-later), made by \`tools/sync-reminders.sh\`.

\`cosmic-ext-parts/\` is a copy of the parts shared by the apps (GPL-3.0-or-later), of which \`new-id\` and
\`log\` are used here; its commit is in \`SOURCE\`. \`tools/copy-to.sh\` of cosmic-ext-parts makes it.

Source commit: cosmic-ext-listastic $commit
EOF2
echo "vendor/reminders-core refreshed from $commit"
