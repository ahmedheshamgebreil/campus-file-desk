#!/usr/bin/env bash
# Shared variables. Usage:  export MY_IP=<your laptop public IP>;  source env.sh
# Run from Azure Cloud Shell (bash) or Linux/WSL/macOS with the Azure CLI installed.
# NOTE: in Cloud Shell, MY_IP must be your LAPTOP's public IP (check https://ifconfig.me
# in your laptop browser), NOT the Cloud Shell's IP.

: "${MY_IP:?Set MY_IP first, e.g. export MY_IP=41.x.x.x}"

export RG=rg-azure-bonus
export LOC=westeurope          # check allowed regions: az account list-locations -o table
export VM_SIZE=Standard_B2s    # 2 vCPU / 4 GiB burstable; use Standard_B1s if on a free offer
export VM=vm-bonus
export ADMIN=azureuser
export IMAGE=Canonical:ubuntu-24_04-lts:server:latest

export VNET=vnet-bonus
export VNET_CIDR=10.0.0.0/16
export SUBNET_PUB=snet-public
export SUBNET_PUB_CIDR=10.0.1.0/24
export SUBNET_PRIV=snet-private
export SUBNET_PRIV_CIDR=10.0.2.0/24
export NSG_PUB=nsg-public
export NSG_PRIV=nsg-private
export PIP=pip-bonus-vm

export DISK=disk-appdata
export SNAP=snap-appdata-1
export DISK_RESTORED=disk-restored

# Storage account names are global, lowercase, 3-24 chars. Generated once and cached.
if [ ! -f .sa_name ]; then echo "stbonus$RANDOM$RANDOM" > .sa_name; fi
export SA=$(cat .sa_name)
export CONTAINER=uploads
