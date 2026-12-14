FROM python:3.11-slim

WORKDIR /app

# Image layout is flattened: app/src -> /app/src, backend/services -> /app/services
# so the import paths (`lumina_rec.*`, `services.inference.*`) are unchanged.
ENV PYTHONPATH=/app/src:/app \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    APPROVED_MODEL_DIR=/app/models/approved

COPY backend/services/inference/requirements.txt services/inference/requirements.txt

RUN pip install --no-cache-dir --upgrade pip && \
    pip install --no-cache-dir \
        --index-url https://download.pytorch.org/whl/cpu \
        torch==2.11.0 && \
    pip install --no-cache-dir \
        -r services/inference/requirements.txt

COPY app/src ./src
COPY backend/services ./services

# Run as an unprivileged user; only the approved-model directory is writable.
RUN useradd --system --uid 10001 --create-home --shell /usr/sbin/nologin appuser && \
    mkdir -p /app/models/approved && \
    chown -R appuser:appuser /app/models
USER appuser

EXPOSE 8000

HEALTHCHECK --interval=15s --timeout=5s --start-period=60s --retries=10 \
    CMD python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/health')"

CMD ["uvicorn", "services.inference.app.main:app", "--host", "0.0.0.0", "--port", "8000", "--workers", "2", "--timeout-keep-alive", "30"]
