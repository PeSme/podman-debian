#!/usr/bin/env bash
# A good new image must be taken, a broken one must be rolled back.
set -euo pipefail
cd ~; . ~/mk.sh
page() { curl -s -m 5 http://127.0.0.1:8080/ || true; }
mk v2 '["httpd","-f","-p","8080","-h","/www"]'
podman auto-update --format '{{.Unit}} {{.Updated}}'
[ "$(page)" = v2 ] || { echo "error: the new image was not taken"; exit 1; }
mk broken '["sleep","1000000"]'
podman auto-update --format '{{.Unit}} {{.Updated}}' || true
[ "$(page)" = v2 ] || { echo "error: no return to the previous image"; exit 1; }
echo "auto-update and rollback work"
