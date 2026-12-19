# Phase B test cases

| ID | Test | Expected result |
|---|---|---|
| B-01 | `GET /health` | HTTP 200 and service status `ok` |
| B-02 | `POST /api/requests` | HTTP 201 and UUID returned |
| B-03 | `GET /api/requests` | Created request is returned from PostgreSQL |
| B-04 | `docker compose ps` | App and database are running and healthy |
| B-05 | `docker compose up -d --force-recreate` then GET | Record remains available |
| B-06 | `docker compose exec app id` | Runtime user is non-root `app` |
| B-07 | Inspect published ports | App exposes 8000; PostgreSQL exposes no host port |
