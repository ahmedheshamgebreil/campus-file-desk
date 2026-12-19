# Campus File Desk - application source

See the repository root `README.md` for the full guide. Quick start:

```bash
cp .env.example .env     # set POSTGRES_PASSWORD (and keep DATABASE_URL consistent)
docker compose up --build -d
./scripts/local_smoke.sh
```

API: `GET /health`, `GET/POST /api/requests`, `GET /api/requests/{id}`, `PATCH /api/requests/{id}/status`,
`POST/GET /api/requests/{id}/attachments`, `GET /api/attachments/{id}/download`.
`STORAGE_MODE=local` stores files under `/data/uploads` (EBS bind mount on EC2); `STORAGE_MODE=s3` stores them in the private
versioned bucket via the EC2 instance role and returns a presigned URL (TTL `PRESIGN_TTL_SECONDS`).
Tests: `pip install -r requirements-dev.txt && pytest -q`.
