#!/usr/bin/env bash
# run-vm.sh <new packages dir> <old packages dir or ''>
# Boots a fresh Debian 13 VM set up like the real machines, upgrades it from a
# locally signed copy of the repository, reboots it and goes back again.
# Needs root or access to /dev/kvm, and: qemu-system-x86 qemu-utils xorriso
# openssh-client curl python3 apt-utils gnupg.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
new="$(realpath "$1")"; old="${2:+$(realpath "$2")}"
w="$(mktemp -d)"; pids=()
cleanup() { for p in "${pids[@]}"; do kill "$p" 2> /dev/null || true; done; rm -rf "${w:?}"; }
trap cleanup EXIT
[ -w /dev/kvm ] || { echo "error: no access to /dev/kvm" >&2; exit 1; }

echo "==> Throwaway key and repository"
export GNUPGHOME="$w/gpg"; mkdir -m 700 "$GNUPGHOME"
gpg --batch --quiet --passphrase '' --quick-gen-key 'test' ed25519 sign never
"$root/scripts/make-repo.sh" "$new" "" "$w/repo"
python3 -m http.server 8000 --bind 127.0.0.1 --directory "$w/repo/site" > /dev/null 2>&1 & pids+=($!)

mkdir -p "$w/t/old"
if [ -n "$old" ] && ls "$old"/podman_*.deb > /dev/null 2>&1; then
  echo "==> Starting from the published version"
  for p in podman golang-github-containers-common golang-github-containers-image; do
    cp "$(ls "$old/${p}"_*.deb | sort -V | tail -1)" "$w/t/old/"
  done
else
  echo "==> Starting from podman 5.8.3 (nothing published yet)"
  python3 - "$w/t/old" <<'P'
import hashlib, json, sys, urllib.request
base = 'https://snapshot.debian.org'
def get(u): return urllib.request.urlopen(base + u, timeout=120).read()
for name, ver, arch in (('podman', '5.8.3+ds1-1', 'amd64'), ('golang-github-containers-common', '0.62.2+ds1-2', 'all'),
                        ('golang-github-containers-image', '5.34.2-1', 'all')):
    r = json.loads(get(f'/mr/binary/{name}/{ver}/binfiles?fileinfo=1'))
    h = next(x['hash'] for x in r['result'] if x['architecture'] == arch)
    data = get('/file/' + h)
    assert hashlib.sha1(data).hexdigest() == h, name
    open(f'{sys.argv[1]}/{name}_{ver}_{arch}.deb', 'wb').write(data)
P
fi
cp "$root"/test/*.sh "$new/version.txt" "$w/repo/site/key.asc" "$w/t/"; cp -r "$root/client" "$w/t/"

echo "==> Virtual machine"
img=https://cloud.debian.org/images/cloud/trixie/latest
curl -fsSL --retry 3 -o "$w/debian-13-genericcloud-amd64.qcow2" "$img/debian-13-genericcloud-amd64.qcow2"
curl -fsSL --retry 3 "$img/SHA512SUMS" | grep ' debian-13-genericcloud-amd64.qcow2$' | (cd "$w" && sha512sum -c -)
qemu-img resize -q "$w/debian-13-genericcloud-amd64.qcow2" 12G
ssh-keygen -q -t ed25519 -N '' -f "$w/id"
mkdir "$w/seed"
printf 'instance-id: test\nlocal-hostname: podman-test\n' > "$w/seed/meta-data"
printf '#cloud-config\ndisable_root: false\nusers:\n  - name: root\n    ssh_authorized_keys:\n      - %s\n' "$(cat "$w/id.pub")" > "$w/seed/user-data"
xorriso -as genisoimage -quiet -volid cidata -joliet -rock -o "$w/seed.iso" "$w/seed" 2> /dev/null
qemu-system-x86_64 -enable-kvm -cpu host -smp 2 -m 3072 -display none -serial "file:$w/console.log" \
  -drive "file=$w/debian-13-genericcloud-amd64.qcow2,if=virtio,cache=unsafe" -drive "file=$w/seed.iso,media=cdrom" \
  -nic user,model=virtio,hostfwd=tcp:127.0.0.1:2222-:22 & pids+=($!)
o=(-i "$w/id" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=5)
vm() { ssh "${o[@]}" -p 2222 root@127.0.0.1 "$@"; }
up() { for _ in $(seq 60); do vm true 2> /dev/null && return; sleep 2; done; tail -30 "$w/console.log"; echo "error: the VM did not start" >&2; return 1; }
up; vm 'cloud-init status --wait > /dev/null || true; mkdir -p /srv/test'
scp "${o[@]}" -q -r -P 2222 "$w"/t/* root@127.0.0.1:/srv/test/
vm 'chmod -R a+rX /srv/test'

echo "==> 1. Old podman with test containers"; vm 'bash /srv/test/guest.sh old'
echo "==> 2. Upgrade, restart, auto-update";   vm 'bash /srv/test/guest.sh upgrade'
echo "==> 3. Reboot"
boot="$(vm cat /proc/sys/kernel/random/boot_id)"; vm 'systemctl reboot' || true
for _ in $(seq 60); do sleep 2; now="$(vm cat /proc/sys/kernel/random/boot_id 2> /dev/null || true)"; [ -n "$now" ] && [ "$now" != "$boot" ] && break; done
[ -n "$now" ] && [ "$now" != "$boot" ] || { echo "error: the VM did not come back" >&2; exit 1; }
vm 'systemctl is-system-running --wait > /dev/null || true; bash /srv/test/guest.sh verify'
echo "==> 4. Back to the old version";         vm 'bash /srv/test/guest.sh back'
echo "==> All container tests passed"
