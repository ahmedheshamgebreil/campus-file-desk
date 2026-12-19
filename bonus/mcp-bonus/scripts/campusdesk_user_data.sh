#!/bin/bash
# EC2 bootstrap (Amazon Linux 2023). Run as root, either as launch user-data or manually after copying the project archive.
# Prerequisite: the project archive (containing the folder with compose.yaml) is at $ARCHIVE (default /opt/campusdesk.zip),
#               e.g.  cd source && zip -r ../campusdesk.zip phaseb_complete   then scp / aws s3 cp it to the instance.
# Result: Docker + Compose installed, separate EBS volume formatted (XFS) and mounted at /mnt/campusdesk-data,
#         stack running via `docker compose up --build -d`. No secrets are baked in: the DB password is generated here.
set -Eeuo pipefail
exec > >(tee /var/log/campusdesk-bootstrap.log | logger -t campusdesk-bootstrap -s 2>/dev/console) 2>&1
ARCHIVE="${ARCHIVE:-/opt/campusdesk.zip}"
APP_UID=10001                                      # must match `useradd --uid 10001` in the Dockerfile
COMPOSE_VERSION="${COMPOSE_VERSION:-v2.32.4}"

[[ -f "$ARCHIVE" ]] || { echo "ERROR: project archive $ARCHIVE not found. Upload it first (see header)." >&2; exit 1; }

dnf install -y docker unzip
systemctl enable --now docker
usermod -aG docker ec2-user || true
mkdir -p /usr/local/lib/docker/cli-plugins
curl -L --fail --retry 3 "https://github.com/docker/compose/releases/download/${COMPOSE_VERSION}/docker-compose-linux-x86_64" \
  -o /usr/local/lib/docker/cli-plugins/docker-compose
chmod +x /usr/local/lib/docker/cli-plugins/docker-compose
docker compose version

# --- EBS data volume: pick the first non-root disk (Nitro instances expose /dev/sdf as /dev/nvme1n1) ---
ROOT_DISK=$(lsblk -no PKNAME "$(findmnt -n -o SOURCE /)" | head -1)
DATA_DEVICE="${DATA_DEVICE:-}"
if [[ -z "$DATA_DEVICE" ]]; then
  DATA_DEVICE=$(lsblk -dpno NAME,TYPE | awk -v root="/dev/$ROOT_DISK" '$2=="disk" && $1!=root {print $1; exit}')
fi
[[ -n "$DATA_DEVICE" && -b "$DATA_DEVICE" ]] || { echo "No non-root EBS block device found" >&2; exit 1; }
blkid "$DATA_DEVICE" >/dev/null 2>&1 || mkfs -t xfs "$DATA_DEVICE"     # format only when empty (never wipes existing data)
mkdir -p /mnt/campusdesk-data
UUID=$(blkid -s UUID -o value "$DATA_DEVICE")
grep -q "UUID=$UUID" /etc/fstab || echo "UUID=$UUID /mnt/campusdesk-data xfs defaults,nofail 0 2" >> /etc/fstab
mount -a
findmnt /mnt/campusdesk-data

# --- deploy the project (never delete the directory we are standing in) ---
cd /opt
rm -rf /opt/_extract /opt/campus-file-desk
mkdir /opt/_extract && unzip -q -o "$ARCHIVE" -d /opt/_extract
SRC=$(dirname "$(find /opt/_extract -maxdepth 3 -name compose.yaml | head -1)")
[[ -n "$SRC" && -f "$SRC/compose.yaml" ]] || { echo "compose.yaml not found in archive" >&2; exit 1; }
mv "$SRC" /opt/campus-file-desk
cd /opt/campus-file-desk
cp .env.example .env
DB_PASSWORD=$(openssl rand -hex 24)
sed -i "s#^POSTGRES_PASSWORD=.*#POSTGRES_PASSWORD=$DB_PASSWORD#" .env
sed -i "s#^DATABASE_URL=.*#DATABASE_URL=postgresql+psycopg://campusdesk:$DB_PASSWORD@db:5432/campusdesk#" .env
sed -i 's#^APP_DATA_DIR=.*#APP_DATA_DIR=/mnt/campusdesk-data#' .env
chmod 600 .env
mkdir -p /mnt/campusdesk-data/postgres /mnt/campusdesk-data/uploads
chown -R "$APP_UID:$APP_UID" /mnt/campusdesk-data/uploads     # fixes the HTTP 500 seen on first attachment (see report, incident I-1)
docker compose up --build -d
docker compose ps
