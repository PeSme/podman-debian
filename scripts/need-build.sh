#!/usr/bin/env bash
# need-build.sh <repository URL> <Debian version>
# Prints true when Debian has a newer revision than the published package, or when
# that package is over 6 days old (Go libraries are compiled in, so their fixes
# only arrive with a rebuild). Any doubt means: build.
set -euo pipefail
url="$1"; debian="$2"
published="$(curl -fsSL --retry 3 -m 30 "$url/Packages" 2>/dev/null |
  awk '/^Package: /{p=$2} /^Version: /&&p=="podman"{print $2}' | sort -V | tail -1 || true)"
echo "Debian: $debian, published: ${published:-none}" >&2
case "$published" in
  "$debian"~deb13.*) ;;
  *) echo true; exit 0 ;;
esac
built="${published##*~deb13.}"; built="${built%%.*}"
age=$(( ($(date -u +%s) - $(date -u -d "$built" +%s)) / 86400 ))
echo "Published build is $age days old" >&2
if [ "$age" -gt 6 ]; then echo true; else echo false; fi
