#!/usr/bin/env bash
# Prepares a Debian 13 container: Go source packages from testing, the Go compiler
# from backports, and everything that gets linked into podman from stable.
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
cat > /etc/apt/sources.list.d/build.sources <<'S'
Types: deb deb-src
URIs: http://deb.debian.org/debian
Suites: testing
Components: main
Signed-By: /usr/share/keyrings/debian-archive-keyring.gpg

Types: deb-src
URIs: http://deb.debian.org/debian
Suites: unstable
Components: main
Signed-By: /usr/share/keyrings/debian-archive-keyring.gpg

Types: deb
URIs: http://deb.debian.org/debian
Suites: trixie-backports
Components: main
Signed-By: /usr/share/keyrings/debian-archive-keyring.gpg
S
cat > /etc/apt/preferences.d/build <<'P'
Package: *
Pin: release a=testing
Pin-Priority: 50

Package: golang-*-dev golang-dbus-dev dh-golang
Pin: release a=testing
Pin-Priority: 990

Package: golang-go golang-any golang-src golang-doc golang-1.* golang-golang-x-tools
Pin: release n=trixie-backports
Pin-Priority: 995
P
# Unpacking ~800 small packages is slow with a disk sync after each file.
echo force-unsafe-io > /etc/dpkg/dpkg.cfg.d/build
apt-get -qq update
