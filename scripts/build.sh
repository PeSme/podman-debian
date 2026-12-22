#!/usr/bin/env bash
# build.sh <output dir>
# Runs as root in a debian:trixie container. Builds podman for Debian 13 from
# Debian's own source, runs its unit tests and collects the packages.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
out="$(mkdir -p "$1" && cd "$1" && pwd)"
export DEBIAN_FRONTEND=noninteractive LC_ALL=C.UTF-8
work=/build

version="$("$here/version.sh")"
new="${version}~deb13.$(date -u +%Y%m%d.%H%M)"
echo "==> podman $version, building as $new"

apt-get -y -qq install dpkg-dev devscripts build-essential fakeroot > /dev/null
id builder > /dev/null 2>&1 || useradd -m builder
mkdir -p "$work" && chown builder: "$work"
asbuilder() { runuser -u builder -- env HOME=/home/builder LC_ALL=C.UTF-8 "$@"; }

cd "$work"
# apt checks the source against Debian's signed index.
asbuilder apt-get source -qq "podman=$version"
cd podman-*/

echo "==> Build dependencies"
apt-get -s build-dep ./ > /tmp/plan
if grep -E '^Inst (libc6|libsubid|libgpgme|libseccomp|libsqlite3|systemd|libsystemd)[^ ]* ' /tmp/plan | grep -i testing; then
  echo "error: a system library would come from testing, the result would not run on Debian 13" >&2
  exit 1
fi
apt-get -y -qq build-dep ./ > /tmp/build-dep.log 2>&1 || { tail -30 /tmp/build-dep.log; exit 1; }

echo "==> Build"
asbuilder env DEBFULLNAME="podman-debian build" DEBEMAIL=noreply@localhost \
  dch --allow-lower-version '.*' -v "$new" -D trixie --force-distribution "Rebuild for Debian 13."
asbuilder env DEB_BUILD_OPTIONS="nocheck parallel=$(nproc)" \
  dpkg-buildpackage -b -us -uc > /tmp/build.log 2>&1 || {
    grep -E '\.go:[0-9]+:[0-9]+|error' /tmp/build.log | tail -20; tail -20 /tmp/build.log; exit 1; }

echo "==> Unit tests"
"$here/unit-tests.sh" "$PWD"

cp "$work"/podman_*"~deb13."*.deb "$out/"
# Podman's configuration files. Architecture-independent, taken unchanged from
# testing and published along, so the VMs get exactly the tested combination.
cd "$out"
apt-get download -qq golang-github-containers-common/testing golang-github-containers-image/testing
echo "$new" > version.txt
ls -la "$out"
