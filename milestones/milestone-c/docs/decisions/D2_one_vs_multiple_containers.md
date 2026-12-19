# D2 - One container or several cooperating services?

| Field | Content |
|---|---|
| **Decision question** | Should the API and PostgreSQL run in one container or as separate Compose services? |
| **Alternatives** | **A. Single container** running the app and a database process (supervisor/entrypoint script). **B. Two Compose services** (`app`, `db`) on a private bridge network (chosen). **C. Managed database (RDS)** instead of a container. |
| **Criteria** | separation of concerns, independent restart/upgrade, attack surface, reproducibility, cost, complexity |
| **Sources** | Docker, *Compose quickstart* https://docs.docker.com/compose/gettingstarted/ - Docker, *Image-building best practices* ("one concern per container") https://docs.docker.com/build/building/best-practices/ |
| **Evidence** | **[measured]** `docker compose ps`: both services Up/healthy; `db` shows `5432/tcp` with no host binding (`evidence/ec2_live_verification.txt`). **[measured]** app -> db query over the Compose network and failure isolation (`failure_scenario.sh` F3, 2026-12-19): db stopped -> `/health` returned 503 `database unavailable: OperationalError` -> db restarted -> `/health` 200 within 1 s, no app restart needed (`evidence/failure_scenario_20261219T174303Z.txt`). **[estimated]** RDS adds an hourly instance charge and IAM/VPC work not permitted/approved in the lab. **[opinion]** A single multi-process container is harder to health-check and update. |
| **Choice and justification** | **B.** The services have different lifecycles (the DB holds state on EBS; the app is stateless and rebuilt often). `depends_on: condition: service_healthy` removes start-order races, and the DB is reachable **only** by service name on the Compose network, so it needs no published port and no security-group rule. It is also the assignment's core pattern. |
| **Limitations** | Both services share one host, so this is not high availability: an EC2 failure takes both down. For production we would move the database to a managed service or a second instance in the private subnet. |
