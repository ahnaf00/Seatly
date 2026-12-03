FROM python:3.12-slim
ENV PYTHONUNBUFFERED=1 PYTHONDONTWRITEBYTECODE=1 PIP_DISABLE_PIP_VERSION_CHECK=1
WORKDIR /app
COPY requirements*.txt ./
RUN pip wheel --wheel-dir=/wheels -r requirements-dev.txt \
    && useradd --create-home worker
COPY docker/dev/start.sh /usr/local/bin/start-worker
USER worker
ENV PATH="/home/worker/.local/bin:${PATH}"
CMD ["sh", "/usr/local/bin/start-worker"]
