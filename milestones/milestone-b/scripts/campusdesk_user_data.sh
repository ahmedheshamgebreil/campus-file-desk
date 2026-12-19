#!/bin/bash
set -Eeuo pipefail
exec > >(tee /var/log/campusdesk-bootstrap.log | logger -t campusdesk-bootstrap -s 2>/dev/console) 2>&1

dnf install -y docker unzip
systemctl enable --now docker
mkdir -p /usr/local/lib/docker/cli-plugins
curl -L --fail --retry 3 https://github.com/docker/compose/releases/download/v2.32.4/docker-compose-linux-x86_64 -o /usr/local/lib/docker/cli-plugins/docker-compose
chmod +x /usr/local/lib/docker/cli-plugins/docker-compose

# Discover the first non-root EBS disk; Nitro instances commonly expose it as /dev/nvme1n1.
ROOT_SRC=$(findmnt -n -o SOURCE / | sed 's/[0-9]*$//')
DATA_DEVICE="${DATA_DEVICE:-}"
if [[ -z "$DATA_DEVICE" ]]; then
  DATA_DEVICE=$(lsblk -dpno NAME,TYPE | awk '$2=="disk"{print $1}' | while read -r d; do [[ "$d" != "$ROOT_SRC" ]] && { echo "$d"; break; }; done)
fi
if [[ -z "$DATA_DEVICE" || ! -b "$DATA_DEVICE" ]]; then echo "No non-root EBS block device found" >&2; exit 1; fi
if ! blkid "$DATA_DEVICE"; then mkfs -t xfs "$DATA_DEVICE"; fi
mkdir -p /mnt/campusdesk-data
UUID=$(blkid -s UUID -o value "$DATA_DEVICE")
grep -q "UUID=$UUID" /etc/fstab || echo "UUID=$UUID /mnt/campusdesk-data xfs defaults,nofail 0 2" >> /etc/fstab
mount -a

mkdir -p /opt/campus-file-desk
cd /opt/campus-file-desk
# Upload the project archive separately, then place it here as campusdesk.zip.
test -f /opt/campusdesk.zip
unzip -q -o /opt/campusdesk.zip
rm -rf /opt/campus-file-desk
mv /opt/phaseb_complete /opt/campus-file-desk
cd /opt/campus-file-desk
cp env.example .env
DB_PASSWORD=$(openssl rand -hex 24)
sed -i "s#^POSTGRES_PASSWORD=.*#POSTGRES_PASSWORD=$DB_PASSWORD#" .env
sed -i "s#^DATABASE_URL=.*#DATABASE_URL=postgresql+psycopg://campusdesk:$DB_PASSWORD@db:5432/campusdesk#" .env
sed -i 's#^APP_DATA_DIR=.*#APP_DATA_DIR=/mnt/campusdesk-data#' .env
mkdir -p /mnt/campusdesk-data/postgres /mnt/campusdesk-data/uploads
chown -R 10001:10001 /mnt/campusdesk-data/uploads
docker compose up --build -d
