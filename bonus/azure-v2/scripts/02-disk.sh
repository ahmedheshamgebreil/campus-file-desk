#!/usr/bin/env bash
# Part 3a: Managed disk, snapshot, recovery. Run from Cloud Shell / laptop (az CLI).
# Usage:  ./02-disk.sh attach | snapshot | restore
set -euo pipefail
source ./env.sh

case "${1:-}" in
attach)
  echo "== Create a 16 GiB Standard SSD managed disk and attach it to the VM (AWS: EBS volume + attach)"
  az disk create -g "$RG" -n "$DISK" -l "$LOC" --size-gb 16 --sku StandardSSD_LRS -o table
  az vm disk attach -g "$RG" --vm-name "$VM" --name "$DISK" --lun 0 -o none
  echo "Attached at LUN 0 -> /dev/disk/azure/scsi1/lun0 inside the VM. Now run vm-bootstrap.sh on the VM."
  ;;
snapshot)
  echo "== (On the VM first: cd ~/campus-file-desk && sudo docker compose stop && sync -> consistent PostgreSQL files)  Create an incremental snapshot (AWS: EBS snapshot)"
  az snapshot create -g "$RG" -n "$SNAP" -l "$LOC" --source "$DISK" --incremental false -o table
  ;;
restore)
  echo "== Create a new disk from the snapshot and attach it at LUN 1"
  SNAP_ID=$(az snapshot show -g "$RG" -n "$SNAP" --query id -o tsv)
  az disk create -g "$RG" -n "$DISK_RESTORED" -l "$LOC" --source "$SNAP_ID" --sku StandardSSD_LRS -o table
  az vm disk attach -g "$RG" --vm-name "$VM" --name "$DISK_RESTORED" --lun 1 -o none
  cat <<'TXT'

Now ON THE VM:
  sudo mkdir -p /restore
  sudo mount /dev/disk/azure/scsi1/lun1 /restore
  ls -l /restore
  cd ~/campus-file-desk && sudo docker compose down
  sudo rm -rf /mnt/campusdesk-data/*
  sudo cp -a /restore/. /mnt/campusdesk-data/
  sudo docker compose up -d
  sudo umount /restore
TXT
  ;;
*)
  echo "Usage: $0 attach|snapshot|restore"; exit 1 ;;
esac
