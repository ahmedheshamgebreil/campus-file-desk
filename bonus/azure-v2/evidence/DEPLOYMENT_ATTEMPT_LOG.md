# Recorded Azure Deployment Attempt Log

This is a condensed record of commands actually issued in the authenticated Azure Cloud Shell session. It is an attempt log, not a success report.

## Environment

```text
Subscription: Azure for Students
Resource group: rg-azure-bonus
Existing resource group location: germanywestcentral
VM target: vm-bonus
Admin user: azureuser
```

## Preparation observations

```text
pip-bonus-vm       Public IP       4.184.121.222
vnet-bonus        Virtual network
  snet-public     10.0.1.0/24
  snet-private    10.0.2.0/24
nsg-public        Network security group
nsg-private       Network security group
```

## VM attempts

The following variants were attempted with `az vm create`, using the existing public subnet and managed identity request:

```text
Standard_B2s       germanywestcentral   failed
Standard_B1s       germanywestcentral   failed; SKU/capacity restriction reported
Standard_DS1_v2    germanywestcentral   failed; SKU/capacity restriction reported
Standard_DS2_v2    germanywestcentral   failed
Standard_D2s_v7    germanywestcentral   failed
Standard_D2s_v7    germanywestcentral, zone 1   failed
Standard_B1s        westeurope with automatic networking   failed
```

The Azure CLI wrapper then displayed:

```text
RuntimeError: The content for this response was already consumed
To check existing issues, please visit:
https://github.com/Azure/azure-cli/issues
```

## Verification result

After the attempts:

```text
az vm show -g rg-azure-bonus -n vm-bonus
ResourceNotFound
```

Therefore, the live evidence supports **infrastructure preparation plus blocked VM provisioning**, not a successful Azure application deployment.
