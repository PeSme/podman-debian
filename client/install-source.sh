#!/usr/bin/env bash
# install-source.sh <repository URL> <public key file>
# Run as root on a Debian 13 machine that has podman from Debian testing.
# Makes apt take podman only from this repository. Installs nothing by itself;
# the next `apt-get --with-new-pkgs upgrade` (or nightly patching) does.
# --undo puts the previous apt settings back.
set -euo pipefail
saved=/root/apt-before-podman-source
if [ "${1:-}" = --undo ]; then
  rm -f /etc/apt/sources.list.d/podman-debian.sources /etc/apt/preferences.d/podman-debian /etc/apt/keyrings/podman-debian.asc
  cp -a "$saved/preferences.d/." /etc/apt/preferences.d/
  apt-get -qq update; echo "Previous apt settings restored"; exit 0
fi
url="${1%/}"; key="$2"
. /etc/os-release
[ "$VERSION_CODENAME" = trixie ] || { echo "error: built for Debian 13 only" >&2; exit 1; }
grep -q 'BEGIN PGP PUBLIC KEY BLOCK' "$key"

if [ ! -e "$saved" ]; then mkdir -p "$saved"; cp -a /etc/apt/preferences.d "$saved/"; fi

# Earlier rules that tie podman to testing would compete with ours.
python3 - <<'P'
import glob, re
for f in glob.glob('/etc/apt/preferences.d/*'):
    s = open(f).read()
    parts = re.split(r'\n\s*\n', s.strip())
    kept = [p for p in parts if not re.search(r'^Package:\s*podman\s*$', p, re.M)]
    if len(kept) != len(parts):
        open(f, 'w').write('\n\n'.join(kept) + '\n')
        print('removed the old podman rule from', f)
P

install -d -m 755 /etc/apt/keyrings
install -m 644 "$key" /etc/apt/keyrings/podman-debian.asc
cat > /etc/apt/sources.list.d/podman-debian.sources <<S
Types: deb
URIs: $url
Suites: ./
Signed-By: /etc/apt/keyrings/podman-debian.asc
S
# From this repository only these three packages, and these three only from here.
cat > /etc/apt/preferences.d/podman-debian <<'P'
Package: *
Pin: release o=podman-debian
Pin-Priority: -1

Package: podman golang-github-containers-common golang-github-containers-image
Pin: release o=podman-debian
Pin-Priority: 995
P
chmod 644 /etc/apt/sources.list.d/podman-debian.sources /etc/apt/preferences.d/podman-debian
apt-get -qq update

# An optional command line tool; its old version blocks the podman update.
if [ "$(dpkg-query -W -f '${db:Status-Status}' containers-storage 2>/dev/null || true)" = installed ]; then
  plan="$(apt-get -s remove containers-storage | sed -n 's/^Remv \([^ ]*\).*/\1/p')"
  [ "$plan" = containers-storage ] || { echo "error: removing containers-storage would also remove: $plan" >&2; exit 1; }
  apt-get -y -qq remove containers-storage > /dev/null; echo "removed containers-storage"
fi
apt-cache policy podman | sed -n 1,3p
