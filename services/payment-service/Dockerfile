FROM node:22-alpine AS deps

WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --omit=dev --no-audit --no-fund \
    && npm cache clean --force

FROM node:22-alpine AS runtime

# Rebuilt on 18 Dec 2026: apk upgrade picks up the busybox fix (CVE-2026-124747).
# The service only needs the node binary. Removing npm, npx, corepack and yarn takes them (and
# their bundled dependencies) out of the running filesystem and the vulnerability scan.
RUN apk upgrade --no-cache \
    && rm -rf /usr/local/lib/node_modules /usr/local/bin/npm /usr/local/bin/npx \
        /usr/local/bin/corepack /usr/local/bin/yarn /usr/local/bin/yarnpkg /opt/yarn-* \
    && addgroup -S -g 10001 seatly \
    && adduser -S -D -H -u 10001 -G seatly seatly

WORKDIR /app
COPY --from=deps /app/node_modules ./node_modules
COPY package.json ./
COPY src ./src
COPY migrations ./migrations

ENV NODE_ENV=production \
    SERVICE_NAME=payment-service \
    APP_ENV=production \
    MANAGEMENT_PORT=8081

USER 10001:10001
EXPOSE 8081
# server.js handles SIGTERM itself (closes the listener, then the pool), so node can be PID 1.
# Migrations run separately: node src/migrate.js
CMD ["node", "src/server.js"]
