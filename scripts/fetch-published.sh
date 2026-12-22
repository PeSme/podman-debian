#!/usr/bin/env bash
# fetch-published.sh <repository URL> <public key> <output dir>
# Downloads the packages published so far, after checking the signature and the
# checksums. Leaves the directory empty when nothing has been published yet.
set -euo pipefail
url="$1"; key="$(realpath "$2")"; out="$3"
mkdir -p "$out"; cd "$out"
code="$(curl -sSL --retry 3 -m 60 -o .InRelease -w '%{http_code}' "$url/InRelease")"
if [ "$code" = 404 ]; then rm -f .InRelease; echo "Nothing published yet"; exit 0; fi
[ "$code" = 200 ] || { echo "error: $url/InRelease returned $code" >&2; exit 1; }
gpg --dearmor < "$key" > .key.gpg
gpgv --keyring ./.key.gpg --output .Release .InRelease
curl -fsSL --retry 3 -m 60 -o .Packages "$url/Packages"
want="$(awk '/^SHA256:/{f=1;next} /^[^ ]/{f=0} f&&$3=="Packages"{print $1}' .Release)"
echo "$want  .Packages" | sha256sum -c --quiet
awk '/^Filename: /{f=$2} /^SHA256: /{s=$2} /^$/{if(f)print s, f; f=s=""} END{if(f)print s, f}' .Packages |
while read -r sum file; do
  file="$(basename "$file")"
  curl -fsSL --retry 3 -m 300 -o "$file" "$url/$file"
  echo "$sum  $file" | sha256sum -c --quiet
done
rm -f .InRelease .Release .Packages .key.gpg
ls -la
