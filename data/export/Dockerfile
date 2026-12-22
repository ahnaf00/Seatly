FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1
WORKDIR /app
RUN groupadd --gid 10001 seatly && useradd --uid 10001 --gid 10001 --no-create-home seatly
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY batch.py export.py commit_watermark.py scheduled_extract.py dispatch.py ./
COPY tests ./tests
USER 10001:10001
CMD ["python", "export.py", "--out-dir", "/out"]
