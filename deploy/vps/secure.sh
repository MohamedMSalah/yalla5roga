#!/usr/bin/env bash
set -Eeuo pipefail
# Run separately after checking key login and the OCI serial console.
[[ $EUID == 0 && ${3:-} == KEY_LOGIN_VERIFIED ]]
domain=$1
[[ $domain =~ ^[a-z0-9][a-z0-9.-]+\.[a-z]{2,}$ ]]
[[ $(sshd -T | awk '$1=="port"{print $2}') == 22 ]]
python3 -c 'import sys,ipaddress; n=ipaddress.ip_network(sys.argv[1]); assert n.prefixlen>0 and ipaddress.ip_address(sys.argv[2]) in n' "$2" "${4:?current client IP}"
ufw allow from "$2" to any port 22 proto tcp
ufw allow 80/tcp
ufw allow 443/tcp
ufw default deny incoming
ufw --force enable
printf '%s\n' 'PermitRootLogin no' 'PasswordAuthentication no' 'KbdInteractiveAuthentication no' 'PubkeyAuthentication yes' > /etc/ssh/sshd_config.d/00-yalla.conf
sshd -t
for setting in 'passwordauthentication no' 'kbdinteractiveauthentication no' 'permitrootlogin no' 'pubkeyauthentication yes'; do
  sshd -T | grep -Fx "$setting" >/dev/null
done
systemctl reload ssh
certbot certonly --webroot -w /var/www/html --keep-until-expiring -d "$domain"
sed "s/DOMAIN/$domain/g" /opt/yalla5roga/nginx.conf > /etc/nginx/conf.d/yalla.conf
nginx -t
systemctl reload nginx
install -d /etc/letsencrypt/renewal-hooks/deploy
printf '%s\n' '#!/bin/sh' 'nginx -t && systemctl reload nginx' > /etc/letsencrypt/renewal-hooks/deploy/yalla
chmod 0755 /etc/letsencrypt/renewal-hooks/deploy/yalla
systemctl enable --now certbot.timer
