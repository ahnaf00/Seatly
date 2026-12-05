FROM python:3.12-slim AS build

ENV PIP_DISABLE_PIP_VERSION_CHECK=1 PIP_NO_CACHE_DIR=1
RUN python -m venv /opt/venv
COPY requirements.txt ./
# Runtime dependencies only (no pytest or fakeredis). pip itself is not needed afterwards.
RUN /opt/venv/bin/pip install -r requirements.txt \
    && /opt/venv/bin/pip uninstall -y pip

FROM python:3.12-slim AS runtime

# Drop the base image's pip as well; the worker never installs packages at runtime.
RUN python -m pip uninstall -y pip \
    && groupadd --system --gid 10001 seatly \
    && useradd --system --uid 10001 --gid 10001 --no-create-home --shell /usr/sbin/nologin seatly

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
