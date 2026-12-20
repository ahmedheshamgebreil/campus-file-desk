#!/usr/bin/env bash
# Part 1 + 2: Resource group, VNet, subnets, NSGs, public IP, Linux VM.
set -euo pipefail
source ./env.sh

echo "== Resource group (AWS: no direct equivalent; closest is a tag/CloudFormation stack)"
az group create --name "$RG" --location "$LOC" -o table

echo "== NSG for the public subnet (AWS: Security Group on a public-subnet instance)"
az network nsg create -g "$RG" -n "$NSG_PUB" -l "$LOC" -o none
# Campus File Desk app port 8000 (as in the AWS design). NO rule for 5432: PostgreSQL stays on the Docker network only.
az network nsg rule create -g "$RG" --nsg-name "$NSG_PUB" -n allow-app-8000 \
  --priority 100 --direction Inbound --access Allow --protocol Tcp \
  --source-address-prefixes Internet --source-port-ranges '*' \
  --destination-address-prefixes '*' --destination-port-ranges 8000 -o none
# SSH only from the administrator's IP
az network nsg rule create -g "$RG" --nsg-name "$NSG_PUB" -n allow-ssh-admin \
  --priority 110 --direction Inbound --access Allow --protocol Tcp \
  --source-address-prefixes "$MY_IP/32" --source-port-ranges '*' \
  --destination-address-prefixes '*' --destination-port-ranges 22 -o none

echo "== NSG for the private subnet"
az network nsg create -g "$RG" -n "$NSG_PRIV" -l "$LOC" -o none
# Only the public subnet may reach SSH on private resources
az network nsg rule create -g "$RG" --nsg-name "$NSG_PRIV" -n allow-ssh-from-public-subnet \
  --priority 100 --direction Inbound --access Allow --protocol Tcp \
  --source-address-prefixes "$SUBNET_PUB_CIDR" --source-port-ranges '*' \
  --destination-address-prefixes '*' --destination-port-ranges 22 -o none
# Explicitly block anything from the Internet (the default DenyAllInBound also does this)
az network nsg rule create -g "$RG" --nsg-name "$NSG_PRIV" -n deny-internet-inbound \
  --priority 200 --direction Inbound --access Deny --protocol '*' \
  --source-address-prefixes Internet --source-port-ranges '*' \
  --destination-address-prefixes '*' --destination-port-ranges '*' -o none

echo "== VNet + subnets, NSGs attached at subnet level"
az network vnet create -g "$RG" -n "$VNET" -l "$LOC" \
  --address-prefixes "$VNET_CIDR" \
  --subnet-name "$SUBNET_PUB" --subnet-prefixes "$SUBNET_PUB_CIDR" \
  --network-security-group "$NSG_PUB" -o none
az network vnet subnet create -g "$RG" --vnet-name "$VNET" -n "$SUBNET_PRIV" \
  --address-prefixes "$SUBNET_PRIV_CIDR" --network-security-group "$NSG_PRIV" -o none

echo "== Static Standard public IP"
az network public-ip create -g "$RG" -n "$PIP" -l "$LOC" \
  --sku Standard --allocation-method Static -o none

echo "== Linux VM in the public subnet (system-assigned managed identity enabled for the RBAC demo)"
az vm create -g "$RG" -n "$VM" -l "$LOC" \
  --image "$IMAGE" --size "$VM_SIZE" \
  --admin-username "$ADMIN" --generate-ssh-keys \
  --vnet-name "$VNET" --subnet "$SUBNET_PUB" \
  --public-ip-address "$PIP" --nsg "" \
  --os-disk-size-gb 30 --storage-sku StandardSSD_LRS \
  --assign-identity '[system]' -o table

IP=$(az network public-ip show -g "$RG" -n "$PIP" --query ipAddress -o tsv)
echo
echo "VM public IP: $IP"
echo "SSH:  ssh $ADMIN@$IP"
echo "Next: ./02-disk.sh attach, then see RUNBOOK.md step 2"
