# Application test cases (local / EC2)

| ID | Test | Expected result |
|---|---|---|
| B-01 | `GET /health` | HTTP 200, `status: ok` (503 if the database is down) |
| B-02 | `POST /api/requests` | HTTP 201 and UUID returned; invalid e-mail -> 422 |
| B-03 | `GET /api/requests` | created request returned from PostgreSQL |
| B-04 | `docker compose ps` | app and db running and healthy |
| B-05 | `docker compose up -d --force-recreate` then GET | record still available |
| B-06 | `docker compose exec app id` | uid 10001 (`app`), not root |
| B-07 | `docker compose ps --format '{{.Service}} {{.Ports}}'` | app publishes 8000; db publishes nothing |
| B-08 | `PATCH /api/requests/{id}/status` with `resolved`; with `bogus` | 200 with new status; 400 |
| B-09 | `POST /api/requests/{id}/attachments` (file) | 201 with attachment id; > 10 MB -> 413 |
| B-10 | `GET /api/requests/{id}/attachments` then `/api/attachments/{id}/download` | list contains the file; download returns identical bytes (local) or a presigned URL (S3) |
| B-11 | create a request with `<script>` in the title and open the UI | text shown literally, no script executes |
| B-12 | `pytest -q` | all unit tests pass |

The cloud-level tests T1-T8 are in `../../docs/test_matrix.md`.
