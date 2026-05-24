# ── Stage 1: build dependencies ───────────────────────────────────────────────
FROM python:3.12-slim AS builder

WORKDIR /build

# Install build toolchain (needed for some compiled wheels)
RUN apt-get update && apt-get install -y --no-install-recommends gcc && rm -rf /var/lib/apt/lists/*

COPY requirements.txt .
RUN pip install --upgrade pip \
 && pip install --prefix=/install --no-cache-dir -r requirements.txt

# ── Stage 2: lean runtime image ────────────────────────────────────────────────
FROM python:3.12-slim AS runtime

# Non-root user for security (aligns with AKS pod security standards)
RUN groupadd -r appuser && useradd -r -g appuser appuser

WORKDIR /app

# Copy installed packages from builder
COPY --from=builder /install /usr/local

# Copy application source
COPY main.py .

# Expose port (matches Kubernetes Service targetPort)
EXPOSE 8000

# Labels for Azure Container Registry and Kubernetes identification
LABEL org.opencontainers.image.title="backend-api" \
      org.opencontainers.image.description="Demo backend API for azure-aks-devops-demo" \
      org.opencontainers.image.source="https://github.com/YOUR_ORG/azure-aks-devops-demo"

USER appuser

# Kubernetes health/readiness probes call /health and /ready
HEALTHCHECK --interval=15s --timeout=5s --start-period=10s --retries=3 \
  CMD python -c "import urllib.request; urllib.request.urlopen('http://localhost:8000/health')"

CMD ["uvicorn", "main:app", "--host", "0.0.0.0", "--port", "8000", "--workers", "2"]
