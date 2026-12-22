# podman for Debian 13

Current podman 5.x, built from Debian's own source package for Debian 13 (trixie)
and published as a signed apt repository.

Why: podman in Debian testing needs testing's system libraries, so a Debian 13
machine that takes only podman from testing stops getting updates.

## What happens every day

`.github/workflows/build.yml` runs these jobs:

| Job | What it does |
| --- | --- |
| check | Compares Debian's newest 5.x source (testing and unstable) with the published package. Builds when there is something newer, or when the published build is a week old. Go libraries are compiled in, so their fixes only arrive with a rebuild |
| build | Builds in a Debian 13 container and runs podman's unit tests. Go source packages come from testing and the compiler from backports; every system library comes from Debian 13, otherwise the build stops |
| test | Boots a Debian 13 virtual machine with the previous podman and running containers, upgrades it, tests auto-update with a good and a broken image, reboots, and goes back to the old version |
| publish | Signs the repository and deploys it to GitHub Pages. Keeps the last 3 versions |
| report | Opens the issue "Podman build is failing", and closes it when it works again |

If anything fails, nothing is published and the last good version stays.

The repository also carries `golang-github-containers-common` and
`golang-github-containers-image`, podman's configuration files, unchanged from Debian.

## A new major version

The file `MAJOR` says which major version is allowed. To move to podman 6, read
its release notes, change the number, push, and start the workflow by hand.

## First setup

1. Create the public repository and push these files to `main`.
2. Settings → Pages → Source: **GitHub Actions**.
   Settings → Environments: make sure `github-pages` exists and that only `main` can
   deploy to it. The signing key is stored there, out of reach of other branches.
3. Run `scripts/new-key.sh <owner>/<repository>`, then commit and push `key.asc`.
4. Actions → build → Run workflow.

## On a machine

```bash
bash client/install-source.sh https://<owner>.github.io/<repository> key.asc
apt-get --with-new-pkgs upgrade
```

Running containers keep running with the old podman until they are restarted.

apt takes only these three packages from here, and nothing else.

Going back to an earlier version:

```bash
apt-cache madison podman
apt-get install --allow-downgrades podman=<version>
```

`client/install-source.sh --undo` restores the previous apt settings.

## Running it locally

Needs Docker, and `/dev/kvm` for the second part.

```bash
docker run --rm -v "$PWD:/src:ro" -v "$PWD/out:/out" debian:trixie \
  bash -c 'bash /src/scripts/apt-setup.sh && bash /src/scripts/build.sh /out'
sudo bash test/run-vm.sh out ""
```
