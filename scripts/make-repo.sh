#!/usr/bin/env bash
# make-repo.sh <new packages dir> <published packages dir or ''> <output dir>
# Creates the signed package repository. Keeps the newest 3 versions of every
# package, so going back is one apt command. Signs with the key in GNUPGHOME.
set -euo pipefail
new="$1"; old="$2"; keep=3
mkdir -p "$3"; out="$(cd "$3" && pwd)"
site="$out/site"; rm -rf "${site:?}"; mkdir "$site"
if [ -n "$old" ]; then find "$old" -maxdepth 1 -name '*.deb' -exec cp -t "$site" {} +; fi
cp "$new"/*.deb "$site/"
cd "$site"
for p in $(for f in *.deb; do dpkg-deb -f "$f" Package; done | sort -u); do
  for f in "$p"_*.deb; do echo "$(dpkg-deb -f "$f" Version) $f"; done | sort -rV |
    tail -n +$((keep + 1)) | while read -r _ f; do rm -- "$f"; done
done
apt-ftparchive packages . | sed 's#^Filename: \./#Filename: #' > Packages
gzip -9nk Packages
apt-ftparchive -o APT::FTPArchive::Release::Origin=podman-debian \
  -o APT::FTPArchive::Release::Label=podman-debian \
  -o APT::FTPArchive::Release::Suite=trixie \
  -o APT::FTPArchive::Release::Architectures=amd64 release . > "$out/Release"
mv "$out/Release" Release
gpg --batch --yes --clearsign --digest-algo SHA512 -o InRelease Release
gpg --armor --export > key.asc
grep -E '^(Package|Version):' Packages | paste - - 
