# syntax=docker/dockerfile:1
# Improvement 1: multi-stage build (wheels compiled/downloaded in "builder", only wheels copied to runtime)
# Improvement 2: non-root runtime user with a FIXED uid/gid (10001) so bind-mounted EBS directories
#                can be chowned deterministically from the host (see scripts/campusdesk_user_data.sh)
# Improvement 3: dependency-layer caching (requirements.txt copied before app code)
FROM python:3.12-slim AS builder
ENV PIP_DISABLE_PIP_VERSION_CHECK=1 PIP_NO_CACHE_DIR=1
WORKDIR /build
COPY requirements.txt .
RUN pip wheel --wheel-dir /wheels -r requirements.txt

FROM python:3.12-slim AS runtime
ENV PIP_DISABLE_PIP_VERSION_CHECK=1 PIP_NO_CACHE_DIR=1 \
    PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1 \
    PATH="/opt/venv/bin:$PATH"
RUN groupadd --system --gid 10001 app \
 && useradd  --system --uid 10001 --gid app --create-home app \
 && python -m venv /opt/venv \
 && mkdir -p /data/uploads \
 && chown -R app:app /data /home/app
COPY --from=builder /wheels /wheels
RUN /opt/venv/bin/pip install --no-index --find-links=/wheels /wheels/* && rm -rf /wheels
WORKDIR /app
COPY app ./app
USER app
EXPOSE 8000
HEALTHCHECK --interval=15s --timeout=5s --retries=5 \
  CMD python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/health', timeout=3)"
CMD ["python", "-m", "uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]
