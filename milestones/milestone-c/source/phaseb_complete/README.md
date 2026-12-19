# Campus File Desk

## Local run

```bash
cp env.example .env
# Set a strong local POSTGRES_PASSWORD and keep DATABASE_URL consistent.
docker compose config
docker compose up --build -d
./scripts/local_smoke.sh
./phase_b_check.sh
```

## Storage modes

`STORAGE_MODE=local` stores attachments on the mounted EBS-backed `/data/uploads` directory. `STORAGE_MODE=s3` uploads attachments to the versioned private S3 bucket using the EC2 `LabRole`; no access keys are embedded in the image or scripts. Set `AWS_REGION`, `S3_BUCKET`, `S3_PREFIX`, and `PRESIGN_TTL_SECONDS` when using S3.

## Evidence

Run `scripts/capture_local_evidence.sh` on a Docker-enabled host. Run the AWS evidence scripts from an authenticated AWS CLI environment and save their outputs below `evidence/`.
