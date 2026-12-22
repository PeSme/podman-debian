#!/usr/bin/env bash
# new-key.sh <owner/repository>
# Creates the signing key, stores the private part as the GitHub secret
# SIGNING_KEY and writes the public part to key.asc. The private part is not
# kept anywhere else: if it is ever lost, run this again and copy the new key.asc
# to the VMs.
set -euo pipefail
repo="$1"; cd "$(dirname "$0")/.."
GNUPGHOME="$(mktemp -d)"; export GNUPGHOME
trap 'gpgconf --kill all 2> /dev/null || true; rm -rf "${GNUPGHOME:?}"' EXIT
chmod 700 "$GNUPGHOME"
gpg --batch --quiet --passphrase '' --quick-gen-key "$repo package signing" ed25519 sign never
gpg --batch --armor --export-secret-keys | gh secret set SIGNING_KEY --repo "$repo" --env github-pages
gpg --armor --export > key.asc
gpg --show-keys --with-fingerprint key.asc
