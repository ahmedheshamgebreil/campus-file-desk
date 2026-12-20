#!/usr/bin/env bash
# Delete EVERYTHING created for the bonus (VM, disks, snapshots, IP, VNet, storage) to avoid charges.
# Do this only after the demo video is recorded and screenshots are taken.
set -euo pipefail
source ./env.sh
read -r -p "Delete resource group $RG and everything in it? (type yes) " ans
[ "$ans" = "yes" ] || exit 1
az group delete --name "$RG" --yes --no-wait
echo "Deletion started. Verify later with: az group exists -n $RG"
