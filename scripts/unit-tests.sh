#!/usr/bin/env bash
# unit-tests.sh <built source tree>
# Runs podman's unit tests as a normal user, with the same exclusions as Debian's package.
set -euo pipefail
tree="$1"
cat > /tmp/unit.sh <<'S'
set -euo pipefail
export GOPATH="$1/_output" GO111MODULE=off GOFLAGS=-trimpath GOCACHE="$HOME/gocache"
export XDG_RUNTIME_DIR="$HOME/run" PATH="$1/_output/bin:$PATH"
mkdir -p -m 700 "$XDG_RUNTIME_DIR"
cd "$GOPATH/src/github.com/containers/podman/v"[0-9]*
tags="apparmor seccomp selinux systemd libsubid"
go list -tags "$tags" ./libpod/... ./pkg/... ./cmd/... 2> /dev/null |
  grep -vE 'pkg/machine|pkg/bindings|libpod/lock/file|cmd/podman/common|/hack' > "$HOME/pkgs"
# TestUnitDirs needs to create namespaces, which Docker blocks. The VM test covers Quadlet.
rc=0
xargs -a "$HOME/pkgs" timeout 1500 go test -vet=off -skip '^TestUnitDirs$' -tags "$tags" > "$HOME/unit.log" 2>&1 || rc=$?
ok="$(grep -c '^ok' "$HOME/unit.log" || true)"
echo "unit tests: $ok packages passed, exit code $rc"
if [ "$rc" != 0 ]; then grep -E -A8 -- '--- FAIL|^FAIL|panic:|build failed' "$HOME/unit.log" | head -80; exit 1; fi
# A run that tested (almost) nothing is not a pass.
[ "$ok" -ge 20 ]
S
runuser -u builder -- env HOME=/home/builder LC_ALL=C.UTF-8 bash /tmp/unit.sh "$tree"
