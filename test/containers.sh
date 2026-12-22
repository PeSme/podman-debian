#!/usr/bin/env bash
# Test containers with the Quadlet features that matter (runs as the app user).
set -euo pipefail
cd ~; Q=~/.config/containers/systemd; mkdir -p $Q ~/data ~/img; echo kept > ~/data/file
cat > ~/mk.sh <<'S'
mk() { # page content, command
  printf 'FROM quay.io/quay/busybox:latest\nRUN mkdir /www && echo %s > /www/index.html\nCMD %s\n' "$1" "$2" > ~/img/Containerfile
  podman build -q -t localhost:5000/app:latest ~/img > /dev/null
  podman push -q localhost:5000/app:latest
}
S
. ~/mk.sh
printf topsecret | podman secret create demo - > /dev/null
printf '[Network]\nNetworkName=web\n' > $Q/web.network
cat > $Q/registry.container <<'C'
[Container]
Image=ghcr.io/project-zot/zot-minimal-linux-amd64:latest
ContainerName=registry
PublishPort=127.0.0.1:5000:5000
[Service]
Restart=always
[Install]
WantedBy=default.target
C
cat > $Q/app.container <<'C'
[Unit]
StartLimitIntervalSec=300
StartLimitBurst=5
[Quadlet]
DefaultDependencies=false
[Container]
Image=localhost:5000/app:latest
AutoUpdate=registry
ContainerName=app
Network=web.network
PublishPort=8080:8080
Volume=%h/data:/data:ro
Secret=demo,type=env,target=DEMO
Label=test.label=1
ReadOnly=true
NoNewPrivileges=true
UserNS=keep-id:uid=65532,gid=65532
User=65532
Notify=healthy
HealthCmd=["wget","-q","-O","/dev/null","http://127.0.0.1:8080/"]
HealthInterval=5s
HealthTimeout=3s
HealthRetries=2
HealthOnFailure=kill
Retry=3
[Service]
Restart=always
TimeoutStartSec=40
MemoryMax=128M
[Install]
WantedBy=default.target
C
cat > $Q/client.container <<'C'
[Unit]
After=app.service
[Container]
Image=quay.io/quay/busybox:latest
ContainerName=client
Network=web.network
Exec=sh -c "echo started; exec sleep 1000000"
StopTimeout=1
[Service]
Restart=always
[Install]
WantedBy=default.target
C
systemctl --user daemon-reload
systemctl --user start registry
curl -fsS --retry 20 --retry-all-errors --retry-delay 1 http://127.0.0.1:5000/v2/ > /dev/null
mk v1 '["httpd","-f","-p","8080","-h","/www"]'
systemctl --user start web-network app client
bash /srv/test/verify.sh v1
