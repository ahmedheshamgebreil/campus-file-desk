# D3 - How should the application image be built?

| Field | Content |
|---|---|
| **Decision question** | Which build design gives a small, safe, quickly rebuilt image for a FastAPI service? |
| **Alternatives** | **A. Single-stage `python:3.12`** (full Debian image, `pip install` after copying the whole tree, runs as root) - `Dockerfile.singlestage`. **B. Multi-stage `python:3.12-slim`** with wheels built in a builder stage, dependency layer cached before app code, non-root fixed uid 10001 (chosen) - `Dockerfile`. **C. Alpine/distroless** base. |
| **Criteria** | image size, rebuild time, security (root vs non-root, packages present), portability, maintainability |
| **Sources** | Docker, *Image-building best practices* (multi-stage builds, layer caching, non-root `USER`) https://docs.docker.com/build/building/best-practices/ |
| **Evidence** | All numbers below are **[measured]** by `scripts/image_compare.sh` on the project's `t3.micro` EC2 instance on 2026-12-19 (`evidence/image_compare_20261219T172934Z.txt`). Image size: baseline 1.26 GB vs improved 266 MB. Cold build (`--no-cache`): 41 s vs 22 s. Rebuild after a code-only change (one line appended to `app/main.py`): 17 s vs 1 s. Runtime user: baseline `uid=0(root)` vs improved `uid=10001(app)`. Single run per image on a shared small instance, so treat the build times as indicative; the size and the user difference are deterministic. **[measured]** the non-root user caused real incident I-1 (uploads directory ownership) - see report section 5. **[opinion]** Alpine uses musl and can break some wheels; distroless complicates debugging. |
| **Choice and justification** | **B.** Quality improvements implemented: (1) multi-stage build, (2) non-root execution with a fixed uid so the host can `chown` the EBS bind mount deterministically, plus (3) dependency-layer caching and (4) a container health check. Slim keeps a shell/`pip` available for troubleshooting during the course. |
| **Limitations** | If image size were the top priority (or a CVE scan demanded a minimal surface), distroless or Alpine would win, at the cost of harder debugging. We did not run a vulnerability scanner; that is future work. |
