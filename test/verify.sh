#!/usr/bin/env bash
# verify.sh <expected page>: checks the test containers, fails on any difference.
set -uo pipefail
cd ~; bad=0
is() { if [ "$2" = "$3" ]; then echo "  ok    $1"; else echo "  FAIL  $1: got '$2', expected '$3'"; bad=1; fi; }
for _ in $(seq 30); do [ "$(podman inspect -f '{{.State.Health.Status}}' app 2>/dev/null)" = healthy ] && break; sleep 1; done
echo "podman $(podman version -f '{{.Client.Version}}')"
is "published port"          "$(curl -s -m 5 http://127.0.0.1:8080/)" "$1"
is "names between containers" "$(podman exec client wget -q -T 5 -O- http://app:8080/)" "$1"
is "secret"                  "$(podman exec app printenv DEMO)" topsecret
is "volume"                  "$(podman exec app cat /data/file)" kept
is "volume is read-only"     "$(podman exec app touch /data/x > /dev/null 2>&1 && echo writable || echo no)" no
is "root is read-only"       "$(podman exec app awk '$2=="/"{print substr($4,1,2)}' /proc/mounts)" ro
is "user in the container"   "$(podman exec app id -u)" 65532
is "user outside"            "$(ps -o user= -p "$(podman inspect -f '{{.State.Pid}}' app)")" app
is "health"                  "$(podman inspect -f '{{.State.Health.Status}}' app)" healthy
is "memory limit"            "$(systemctl --user show app -p MemoryMax --value)" 134217728
is "logs"                    "$(podman logs client 2>&1 | tail -1)" started
is "way out to the internet" "$(podman exec client wget -q -T 10 -O- http://deb.debian.org/ > /dev/null 2>&1 && echo yes)" yes
is "failed services"         "$(systemctl --user --failed --no-legend --plain | wc -l)" 0
exit $bad
