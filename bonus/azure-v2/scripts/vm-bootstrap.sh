#!/usr/bin/env bash
# Run ON THE VM after copying the project to ~/campus-file-desk (scp -r app azureuser@<ip>:~/campus-file-desk).
# Installs Docker, formats/mounts the managed data disk at /mnt/campusdesk-data (same path as the AWS design),
# generates a random DB password (nothing committed) and starts the Compose stack.
set -euo pipefail

sudo apt-get update -y
sudo apt-get install -y docker.io docker-compose-v2 curl openssl
sudo systemctl enable --now docker
sudo usermod -aG docker "$USER"

DEV=/dev/disk/azure/scsi1/lun0
[ -e "$DEV" ] || { echo "Data disk missing at $DEV. Run ./02-disk.sh attach first."; exit 1; }
sudo blkid "$DEV" >/dev/null 2>&1 || sudo mkfs.ext4 -L campusdata "$DEV"
sudo mkdir -p /mnt/campusdesk-data
UUID=$(sudo blkid -s UUID -o value "$DEV")
grep -q "$UUID" /etc/fstab || echo "UUID=$UUID /mnt/campusdesk-data ext4 defaults,nofail 0 2" | sudo tee -a /etc/fstab
sudo mount -a
sudo mkdir -p /mnt/campusdesk-data/postgres /mnt/campusdesk-data/uploads
sudo chown -R 10001:10001 /mnt/campusdesk-data/uploads   # UID of the non-root app user in the image
df -h /mnt/campusdesk-data

cd ~/campus-file-desk
cp -n .env.example .env
PW=$(openssl rand -hex 24)
sed -i "s#^POSTGRES_PASSWORD=.*#POSTGRES_PASSWORD=$PW#" .env
sed -i "s#^DATABASE_URL=.*#DATABASE_URL=postgresql+psycopg://campusdesk:$PW@db:5432/campusdesk#" .env
sed -i "s#^APP_DATA_DIR=.*#APP_DATA_DIR=/mnt/campusdesk-data#" .env
sudo docker compose up --build -d
sleep 10
sudo docker compose ps
curl -s localhost:8000/health && echo
echo "Open http://<VM public IP>:8000/ in the browser."
