FROM node:22-alpine AS build

WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --no-audit --no-fund
COPY . .
RUN npm run build

FROM nginxinc/nginx-unprivileged:1.30-alpine@sha256:f5116ed4606f3eb015dd4a8e28cb9b351476dc0ad4bc6e9f93b19cec130cdf03 AS runtime

# Serve only the built app: drop the base image's sample pages and site config.
USER root
# Rebuilt on 18 Dec 2026 to pick up the busybox fixes (CVE-2026-124747, CVE-2026-38754).
# Seatly uses the built-in HTTP modules and the patched Alpine nginx package. Alpine keeps only the
# newest revision of a package, so track the 1.30 stable line instead of one revision.
RUN apk del nginx-module-geoip nginx-module-image-filter nginx-module-njs nginx-module-xslt nginx \
    && apk add --no-cache 'nginx~1.30' \
    && apk upgrade --no-cache
RUN rm -rf /usr/share/nginx/html/* /etc/nginx/conf.d/*
COPY docker/nginx.conf /etc/nginx/nginx.conf
COPY docker/security-headers.conf /etc/nginx/security-headers.conf
COPY --from=build /app/dist /usr/share/nginx/html

USER 10001:10001
EXPOSE 8080 8081
ENV SEATLY_ENVIRONMENT=local
# Skip the base image's entrypoint scripts: they rewrite files under /etc/nginx at start-up,
# which fails on the read-only root filesystem this image is designed for.
ENTRYPOINT []
# Write the runtime config to the /tmp mount (FR-WEB-09; only local, dev or prod is accepted,
# anything else falls back to local), then run nginx as PID 1.
CMD ["/bin/sh", "-c", "case \"$SEATLY_ENVIRONMENT\" in local|dev|prod) env=\"$SEATLY_ENVIRONMENT\" ;; *) env=local ;; esac; printf '{\"environment\":\"%s\"}\n' \"$env\" > /tmp/seatly-config.json && exec nginx -g 'daemon off;'"]
