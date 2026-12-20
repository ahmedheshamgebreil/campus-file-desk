#!/usr/bin/env bash
# Part 3b + 4: Storage account, Blob container, SAS, RBAC (least privilege).
# Run from Cloud Shell / laptop (az CLI).
set -euo pipefail
source ./env.sh

SUB_ID=$(az account show --query id -o tsv)

echo "== Storage account (AWS: S3 bucket lives inside a storage account here)"
az storage account create -g "$RG" -n "$SA" -l "$LOC" \
  --sku Standard_LRS --kind StorageV2 \
  --allow-blob-public-access false --min-tls-version TLS1_2 \
  --https-only true -o table
SA_ID=$(az storage account show -g "$RG" -n "$SA" --query id -o tsv)

echo "== RBAC: give MYSELF data-plane access (Owner of the subscription does NOT include blob data access)"
ME=$(az ad signed-in-user show --query id -o tsv)
az role assignment create --assignee-object-id "$ME" --assignee-principal-type User \
  --role "Storage Blob Data Contributor" --scope "$SA_ID" -o none
echo "Waiting 60s for the role assignment to propagate..."; sleep 60

echo "== Create private container and upload a file"
az storage container create --account-name "$SA" -n "$CONTAINER" --auth-mode login -o none
echo "Hello from Azure Blob Storage - $(date -u)" > report.txt
az storage blob upload --account-name "$SA" -c "$CONTAINER" -n report.txt -f report.txt \
  --auth-mode login --overwrite -o none

echo "== Retrieve the file"
az storage blob download --account-name "$SA" -c "$CONTAINER" -n report.txt -f downloaded.txt \
  --auth-mode login -o none && cat downloaded.txt

echo "== Anonymous access must FAIL (container is private)"
BLOB_URL="https://$SA.blob.core.windows.net/$CONTAINER/report.txt"
curl -s -o /dev/null -w "Anonymous GET -> HTTP %{http_code}\n" "$BLOB_URL"

echo "== User-delegation SAS: read-only, HTTPS only, expires in 1 hour"
EXPIRY=$(date -u -d "+1 hour" '+%Y-%m-%dT%H:%MZ')   # GNU date (Cloud Shell/Linux/WSL)
SAS_URL=$(az storage blob generate-sas --account-name "$SA" -c "$CONTAINER" -n report.txt \
  --permissions r --expiry "$EXPIRY" --https-only --as-user --auth-mode login --full-uri -o tsv)
echo "SAS URL (valid 1h): $SAS_URL"
curl -s -w "\nSAS GET -> HTTP %{http_code}\n" "$SAS_URL"

echo "== RBAC least privilege for the APP (VM managed identity; replaces the AWS LabRole instance profile)"
PRINCIPAL=$(az vm show -g "$RG" -n "$VM" --query identity.principalId -o tsv)
# 1) read/write blobs, but ONLY in the 'uploads' container
az role assignment create --assignee-object-id "$PRINCIPAL" --assignee-principal-type ServicePrincipal \
  --role "Storage Blob Data Contributor" \
  --scope "$SA_ID/blobServices/default/containers/$CONTAINER" -o none
# 2) may request a user-delegation key (needed to mint SAS links); nothing else at account level
az role assignment create --assignee-object-id "$PRINCIPAL" --assignee-principal-type ServicePrincipal \
  --role "Storage Blob Delegator" --scope "$SA_ID" -o none

echo "== Verify the assignments"
az role assignment list --assignee "$PRINCIPAL" --all \
  --query "[].{role:roleDefinitionName,scope:scope}" -o table

cat <<TXT

Switch the app to Blob mode ON THE VM:
  cd ~/campus-file-desk
  sed -i 's/^STORAGE_MODE=.*/STORAGE_MODE=azure_blob/; s/^AZURE_STORAGE_ACCOUNT=.*/AZURE_STORAGE_ACCOUNT=$SA/' .env
  sudo docker compose up -d
  # create a request in the UI, then upload an attachment:
  curl -s -F file=@/etc/hostname http://localhost:8000/api/requests/<REQUEST_ID>/attachments
  # the response has download_url (5-minute SAS). Open it -> works. After 5 minutes -> 403.

Prove least privilege (optional, on the VM):
  curl -sL https://aka.ms/InstallAzureCLIDeb | sudo bash ; az login --identity
  az storage container list --account-name $SA --auth-mode login     # FAILS: no account-level data access
TXT
