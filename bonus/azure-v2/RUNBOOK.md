# Azure bonus on Campus File Desk: runbook (Kali)

**What changed:** `app/` is now the v2 Campus File Desk (XSS-safe UI, 10 MB upload limit, attachment list/download, non-root uid 10001, 10 unit tests) with an extra
`STORAGE_MODE=azure_blob` that uses the VM's **managed identity** (no account keys anywhere) and returns a short-lived read-only SAS link.
Run `pip install -r requirements-dev.txt && pytest -q` in `app/` first if you want proof: **10 passed**.
Do the `az` commands and `ssh/scp` from the SAME machine whose public IP is `MY_IP` (the NSG allows SSH only from it). Azure Cloud Shell can run the `az`
commands, but not ssh/scp to the VM (its IP is not `MY_IP`).

Install the CLI first (apt is broken on your Kali, so use the venv):
`python3 -m venv ~/azenv && ~/azenv/bin/pip install azure-cli && echo 'export PATH="$HOME/azenv/bin:$PATH"' >> ~/.bashrc && source ~/.bashrc`
then `az login --use-device-code` and `az account show`. 📸 = take a screenshot.

## 1. Network + VM
```bash
cd scripts && chmod +x *.sh
export MY_IP=$(curl -s https://ifconfig.me)    # VPN off
source env.sh
./01-network-and-vm.sh
```
📸 VNet/subnets, nsg-public rules (8000 + 22 only, no 5432), VM overview.
If region/size is blocked, edit LOC / VM_SIZE in env.sh (try northeurope, uaenorth, Standard_B2s_v2).

## 2. Data disk + the app
```bash
./02-disk.sh attach
IP=$(az network public-ip show -g $RG -n $PIP --query ipAddress -o tsv)
scp -r ../app $ADMIN@$IP:~/campus-file-desk
scp vm-bootstrap.sh $ADMIN@$IP:~/
ssh $ADMIN@$IP 'bash ~/vm-bootstrap.sh'
```
Open `http://$IP:8000/`, create 2-3 requests, attach a file via the API. 📸 (UI + `docker compose ps` + `df -h /mnt/campusdesk-data`)

## 3. Snapshot and recovery
```bash
ssh $ADMIN@$IP 'cd ~/campus-file-desk && sudo docker compose stop && sync'
./02-disk.sh snapshot                                   # 📸
ssh $ADMIN@$IP 'cd ~/campus-file-desk && sudo docker compose down && sudo rm -rf /mnt/campusdesk-data/*'
# (docker compose up now would give an EMPTY database: 📸 proof of loss, then docker compose down again)
./02-disk.sh restore                                    # run the printed commands on the VM
```
Refresh the app: requests and attachment are back. 📸

## 4. Blob + SAS + RBAC + app in Blob mode
```bash
./03-storage-rbac.sh        # prints the exact commands to switch the app to STORAGE_MODE=azure_blob
```
📸 anonymous 4xx, SAS 200, role assignments table, app upload returning `download_url`.
If Azure AD calls are blocked on your tenant, tell the teaching team (the brief allows an approved alternative).

## 5. Finish
Fill the [placeholders] in `Azure_Bonus_Report.docx`, paste screenshots, record the video (use DEMO_SCRIPT.md from the first pack,
and mention the PostgreSQL container is not reachable from outside), then `./99-cleanup.sh`.
