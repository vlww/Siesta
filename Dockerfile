# Siesta backend + crew console for Cloud Run. Secrets come from the service's env vars, never from the image.
FROM python:3.13-slim
WORKDIR /srv
ENV PYTHONUNBUFFERED=1 PIP_NO_CACHE_DIR=1
COPY requirements.txt .
RUN pip install -r requirements.txt
COPY backend backend
COPY models models
COPY brand brand
COPY dashboard dashboard
COPY dashboard-v2/dist dashboard-v2/dist
COPY data data
CMD exec uvicorn backend.main:app --host 0.0.0.0 --port ${PORT:-8080} --proxy-headers --forwarded-allow-ips='*'
