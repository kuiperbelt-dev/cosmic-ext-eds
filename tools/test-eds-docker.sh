#!/usr/bin/env bash
# The rig tests in a clean container of another system, against the Evolution Data Server it ships:
# 3.52 on Ubuntu 24.04, the oldest one the apps support, and 3.56 on Debian 13.
#
#   tools/test-eds-docker.sh [test|test-alerts] [cargo test args]    default: test, the eds-calendar rig
#
# IMAGE is the container image, ubuntu:24.04 by default (debian:13 works too). CPUS is how many cores it may
# use, 8 or all there are by default. The files of this checkout are copied in, uncommitted ones too; nothing of the host is
# mounted, and the build goes away with the container. Needs docker and network access. The exit status is
# that of the tests.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
IMAGE=${IMAGE:-ubuntu:24.04}
cores=$(nproc)
CPUS=${CPUS:-$((cores < 8 ? cores : 8))}
case "${1:-test}" in
    test | test-alerts) ;;
    *) sed -n '2,11p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 2 ;;
esac
command -v docker >/dev/null || { echo "test-eds-docker: docker is missing" >&2; exit 1; }

# shellcheck disable=SC2016
inside='
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
mkdir -p /work/src
tar -x --no-same-owner -C /work/src
exec </dev/null
apt-get update -qq
# tzdata is for the made-up server, which knows the time zones by name.
apt-get install -y -qq --no-install-recommends build-essential ca-certificates curl dbus-daemon \
    evolution-data-server libecal-2.0-3 libglib2.0-dev pkg-config procps python3 python3-dateutil \
    python3-gi systemd tzdata >/dev/null
echo "$(. /etc/os-release; echo "$PRETTY_NAME"), Evolution Data Server $(dpkg-query -W -f "\${Version}" evolution-data-server)"
useradd -m tester
chown -R tester /work
exec setpriv --reuid tester --regid tester --init-groups env -i HOME=/home/tester USER=tester \
    PATH=/home/tester/.cargo/bin:/usr/local/bin:/usr/bin:/bin LANG=C.UTF-8 CARGO_BUILD_JOBS="$CARGO_BUILD_JOBS" \
    bash -euo pipefail -c "
        curl -sSf https://sh.rustup.rs | sh -s -- -y -q --profile minimal --default-toolchain stable >/dev/null
        cd /work/src
        exec tools/test-eds.sh \"\$@\"" tests "$@"
'
[ $# -gt 0 ] || set -- test
git ls-files -co --exclude-standard -z | tar -c --null --ignore-failed-read -T - |
    docker run --rm -i --init --cpus "$CPUS" --cpu-shares 256 -e CARGO_BUILD_JOBS="$CPUS" "$IMAGE" \
        bash -c "$inside" test-eds-docker "$@"
