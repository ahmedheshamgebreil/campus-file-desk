# Azure Bonus v2 — Evidence Pack

**Evidence type:** Recorded live Azure Portal evidence

**Account/session:** Azure Portal session authenticated as `khaled.abdelrasoul.2024@aiu.edu.eg`

**Subscription:** Azure for Students

**Resource group:** `rg-azure-bonus`

**Target region:** `germanywestcentral`

## Evidence scope

This pack contains screenshots captured from the authenticated Azure Portal during the live deployment attempt. It does **not** claim that the VM or application deployment succeeded.

| ID | File | What it proves | Status |
|---|---|---|---|
| 01 | `screenshots/01-portal-resources.webp` | Azure Portal was open in the authenticated session and displayed the existing resource group context and existing public IP resource. | Recorded |
| 02 | `screenshots/02-vm-deployment-failure.webp` | The final live VM creation attempt returned the Azure CLI response-consumption error instead of producing a VM. | Recorded |

## Existing resources observed

The live session showed the following resources associated with the Azure Bonus work:

- Resource group: `rg-azure-bonus`
- Virtual network: `vnet-bonus`
- Public subnet: `snet-public` (`10.0.1.0/24`)
- Private subnet: `snet-private` (`10.0.2.0/24`)
- Public IP: `pip-bonus-vm` with recorded address `4.184.121.222`
- Network security groups: `nsg-public` and `nsg-private`

These observations are evidence of resource preparation only. They are not evidence that an application was deployed or reachable.

## VM deployment result

The requested VM resource `vm-bonus` was not created. Multiple small VM sizes were attempted because the initial package size was not available in the selected region. The Azure CLI repeatedly ended with:

```text
RuntimeError: The content for this response was already consumed
```

The Cloud Shell debug output also indicated regional SKU/capacity restrictions for the attempted small sizes. A final fallback attempt was made in `westeurope` using Azure automatic networking and `Standard_B1s`; it did not produce a `vm-bonus` resource either.

## Submission wording

Use wording such as:

> Azure infrastructure preparation was executed in the Azure for Students subscription. The resource group, virtual network, subnets, network security groups, and public IP were created and inspected successfully. VM provisioning was attempted with multiple low-cost SKUs and regions, but the Azure Student subscription/region capacity restrictions prevented creation of the VM. No fabricated application screenshots or successful deployment claims are included.

Do not describe the application as live, reachable, or successfully deployed on Azure based on this evidence pack.

## Limitations

- No Azure VM was created.
- No SSH session to an Azure VM was established.
- No Docker Compose deployment was executed on Azure.
- No public application endpoint was validated.
- No Azure Blob integration was validated against a live VM.
- No demo video was generated because there was no successful live deployment to demonstrate.
