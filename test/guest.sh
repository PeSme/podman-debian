#!/usr/bin/env bash
# Runs inside the test VM as root: guest.sh old|upgrade|verify|back
set -euo pipefail
export LC_ALL=C DEBIAN_FRONTEND=noninteractive
T=/srv/test
asapp() { runuser -l app -c "export XDG_RUNTIME_DIR=/run/user/\$(id -u); $*" < /dev/null; }
restart() { asapp "systemctl --user daemon-reload && systemctl --user restart app client"; }
pids() { asapp "podman inspect -f '{{.State.Pid}}' app client" | paste -sd' '; }

case "$1" in
old)
  # The same starting point as the real machines: testing's podman pinned on stable.
  echo 'deb http://deb.debian.org/debian testing main' > /etc/apt/sources.list.d/debian-testing.list
  printf 'Package: *\nPin: release a=testing\nPin-Priority: 100\n\nPackage: passt\nPin: release a=testing\nPin-Priority: 990\n\nPackage: podman\nPin: release a=testing\nPin-Priority: 990\n' > /etc/apt/preferences.d/testing
  echo force-unsafe-io > /etc/dpkg/dpkg.cfg.d/test
  apt-get -qq update
  # The first upgrade starts from testing's 5.8.3, where this optional tool gets in the way.
  extra=(); if ls $T/old/podman_5.8.3+ds1-1_* > /dev/null 2>&1; then extra=(containers-storage/trixie); fi
  apt-get -y -qq install $T/old/*.deb "${extra[@]}" uidmap netavark aardvark-dns passt crun curl dbus-user-session > /tmp/old.log 2>&1 || { tail -20 /tmp/old.log; exit 1; }
  useradd -m -s /bin/bash app; loginctl enable-linger app
  mkdir -p /etc/containers/registries.conf.d
  printf '[[registry]]\nlocation="localhost:5000"\ninsecure=true\n' > /etc/containers/registries.conf.d/local.conf
  sleep 3
  asapp "bash $T/containers.sh" ;;
upgrade)
  before="$(pids)"
  bash $T/client/install-source.sh http://10.0.2.2:8000 $T/key.asc
  # The command the nightly patching uses.
  apt-get -y -qq -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold --with-new-pkgs upgrade > /tmp/up.log 2>&1 || { tail -20 /tmp/up.log; exit 1; }
  have="$(dpkg-query -W -f '${Version}' podman)"; want="$(cat $T/version.txt)"
  [ "$have" = "$want" ] || { echo "error: podman is $have, expected $want"; apt-cache policy podman; exit 1; }
  [ "$before" = "$(pids)" ] || { echo "error: the upgrade restarted running containers"; exit 1; }
  if dpkg-query -W -f '${Version}\n' libc6 | grep -v deb13; then echo "error: libc6 is not from stable"; exit 1; fi
  echo "upgraded to $have, running containers untouched"
  asapp "bash $T/verify.sh v1"; restart; asapp "bash $T/verify.sh v1"
  asapp "bash $T/autoupdate.sh"; asapp "bash $T/verify.sh v2" ;;
verify)
  asapp "bash $T/verify.sh v2" ;;
back)
  bash $T/client/install-source.sh --undo
  apt-get -y -qq --allow-downgrades install $T/old/*.deb > /tmp/back.log 2>&1 || { tail -20 /tmp/back.log; exit 1; }
  restart; asapp "bash $T/verify.sh v2" ;;
esac
