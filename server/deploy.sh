#!/bin/sh
# Installs or updates the MedBox backup service on a Linux server with systemd.
# Usage: server/deploy.sh root@my-server
set -eu
HOST="${1:?usage: server/deploy.sh user@host}"
cd "$(dirname "$0")"
scp -q medbox_backup.py medbox-backup.service medbox-snapshot.service medbox-snapshot.timer "$HOST:/tmp/"
ssh "$HOST" 'set -e
id medbox >/dev/null 2>&1 || useradd --system --home /var/lib/medbox-backup --shell /usr/sbin/nologin medbox
install -d -o medbox -g medbox -m 750 /var/lib/medbox-backup
install -d -m 755 /opt/medbox-backup
install -m 644 /tmp/medbox_backup.py /opt/medbox-backup/medbox_backup.py
install -m 644 /tmp/medbox-backup.service /tmp/medbox-snapshot.service /tmp/medbox-snapshot.timer /etc/systemd/system/
rm -f /tmp/medbox_backup.py /tmp/medbox-*.service /tmp/medbox-snapshot.timer
systemctl daemon-reload
systemctl enable --now medbox-backup.service medbox-snapshot.timer
systemctl restart medbox-backup.service
sleep 1; systemctl is-active medbox-backup.service'
