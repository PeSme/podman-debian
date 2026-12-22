#!/usr/bin/env bash
# Prints the newest podman source version in Debian testing/unstable within the
# allowed major version (file MAJOR). Needs apt-setup.sh to have run.
set -euo pipefail
major="$(cat "$(dirname "$0")/../MAJOR")"
best=""
while read -r v; do
  case "$v" in "$major".*) ;; *) continue ;; esac
  if [ -z "$best" ] || dpkg --compare-versions "$v" gt "$best"; then best="$v"; fi
done < <(apt-cache showsrc podman | sed -n 's/^Version: //p')
if [ -z "$best" ]; then
  echo "No podman $major.x source in Debian testing or unstable any more. Time to decide on the next major version (file MAJOR)." >&2
  exit 1
fi
echo "$best"
