#!/usr/bin/env bash
set -Eeuo pipefail
[[ $EUID == 0 ]]
cd "$(dirname "$0")"
. /etc/os-release
[[ $ID == ubuntu && $VERSION_ID == 24.04 && $(dpkg --print-architecture) == arm64 ]]
uname -m
free -h
df -h /
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y ca-certificates curl nginx certbot ufw unattended-upgrades fail2ban
# Apply security updates only. Keep reboots under operator control.
printf '%s\n' 'APT::Periodic::Update-Package-Lists "1";' \
  'APT::Periodic::Unattended-Upgrade "1";' \
  'Unattended-Upgrade::Automatic-Reboot "false";' > /etc/apt/apt.conf.d/52yalla-security
systemctl enable --now apt-daily.timer apt-daily-upgrade.timer
unattended-upgrade
timedatectl set-ntp true
printf '%s\n' '[sshd]' 'enabled = true' 'backend = systemd' > /etc/fail2ban/jail.d/yalla-sshd.local
fail2ban-client -t
systemctl enable --now fail2ban
systemctl reload fail2ban
fail2ban-client status sshd
if ! docker compose version >/dev/null 2>&1; then
  install -m 0755 -d /etc/apt/keyrings
  curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
  chmod a+r /etc/apt/keyrings/docker.asc
  echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu $VERSION_CODENAME stable" > /etc/apt/sources.list.d/yalla-docker.list
  apt-get update
  apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
fi
systemctl enable --now docker nginx
docker version
[[ $(docker version --format '{{.Server.Version}}' | cut -d. -f1) -ge 28 ]]
docker compose version
dpkg --compare-versions "$(docker compose version --short | sed 's/^v//')" ge 2.33.1
install -d -m 0755 /opt/yalla5roga /srv/yalla5roga
install -d -m 0700 /etc/yalla5roga /var/backups/yalla5roga
install -m 0644 ../compose.production.yaml egypt.sha256 nginx.conf /opt/yalla5roga/
install -m 0755 control promote /opt/yalla5roga/
if [[ ! -e /srv/yalla5roga/worker.lock ]]; then
  install -m 0444 /dev/null /srv/yalla5roga/worker.lock
fi
if [[ ! -f /etc/nginx/yalla-upstream.inc ]]; then
  echo 'server 127.0.0.1:3000;' > /etc/nginx/yalla-upstream.inc
fi
if [[ ! -e /etc/yalla5roga/production.env ]]; then
  install -m 0440 -g 1000 production.env.example /etc/yalla5roga/production.env
fi
for command in start stop restart status logs update rollback backup cleanup import restore; do
  ln -sfn /opt/yalla5roga/control "/usr/local/bin/yalla5roga-$command"
done
