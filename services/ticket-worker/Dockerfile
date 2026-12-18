FROM python:3.12-alpine@sha256:f78d4aeebc7903c6a445e7480e2d765dc0f67e6d235564e66f1f556172e60612 AS build

ENV PIP_DISABLE_PIP_VERSION_CHECK=1 PIP_NO_CACHE_DIR=1
RUN python -m venv /opt/venv
COPY requirements.txt ./
# Runtime dependencies only (no pytest or fakeredis). pip itself is not needed afterwards.
RUN /opt/venv/bin/pip install -r requirements.txt \
    && /opt/venv/bin/pip uninstall -y pip

FROM python:3.12-alpine@sha256:f78d4aeebc7903c6a445e7480e2d765dc0f67e6d235564e66f1f556172e60612 AS runtime

# Rebuilt on 17 Dec 2026 to pick up the krb5-libs and sqlite-libs fixes (CVE-2026-137717, CVE-2026-119586).
# Rebuilt again on 18 Dec 2026 to pick up the busybox fix (CVE-2026-124747).
# Drop the base image's pip as well; the worker never installs packages at runtime.
RUN apk upgrade --no-cache \
    && python -m pip uninstall -y pip \
    && addgroup -S -g 10001 seatly \
    && adduser -S -D -H -u 10001 -G seatly -s /sbin/nologin seatly

WORKDIR /app
COPY --from=build /opt/venv /opt/venv
COPY main.py management.py worker.py ./

ENV PATH="/opt/venv/bin:${PATH}" \
    PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    SERVICE_NAME=ticket-worker \
    APP_ENV=production \
    MANAGEMENT_PORT=8081

USER 10001:10001
EXPOSE 8081
# main.py handles SIGTERM and SIGINT itself, so python can be PID 1.
CMD ["python", "-m", "main"]
