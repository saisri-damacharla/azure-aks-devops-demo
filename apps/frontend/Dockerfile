# ── Stage 1: build (optional – useful if you add a JS build step later) ────────
FROM node:20-alpine AS builder
WORKDIR /build
COPY index.html .
# No npm build step needed for plain HTML; copy directly
RUN cp index.html /build/dist.html

# ── Stage 2: nginx runtime ─────────────────────────────────────────────────────
FROM nginx:1.27-alpine AS runtime

# Remove default site config; inject ours
RUN rm /etc/nginx/conf.d/default.conf
COPY nginx.conf /etc/nginx/conf.d/app.conf

# Copy static assets
COPY index.html /usr/share/nginx/html/index.html

# Non-root: nginx listens on 80 internally, mapped by k8s Service
# Use official nginx non-root image approach: write PID to tmp
RUN sed -i 's|/var/run/nginx.pid|/tmp/nginx.pid|' /etc/nginx/nginx.conf \
 && sed -i 's|user  nginx;||' /etc/nginx/nginx.conf

EXPOSE 80

LABEL org.opencontainers.image.title="frontend" \
      org.opencontainers.image.description="Demo frontend for azure-aks-devops-demo" \
      org.opencontainers.image.source="https://github.com/YOUR_ORG/azure-aks-devops-demo"

HEALTHCHECK --interval=15s --timeout=5s --start-period=5s --retries=3 \
  CMD wget -qO- http://localhost/health || exit 1

CMD ["nginx", "-g", "daemon off;"]
