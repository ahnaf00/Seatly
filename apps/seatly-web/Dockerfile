FROM node:22-alpine AS build

WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --no-audit --no-fund
COPY . .
RUN npm run build

FROM nginxinc/nginx-unprivileged:1.30-alpine AS runtime

# Serve only the built app: drop the base image's sample pages and site config.
USER root
RUN rm -rf /usr/share/nginx/html/* /etc/nginx/conf.d/*
COPY docker/nginx.conf /etc/nginx/nginx.conf
COPY docker/security-headers.conf /etc/nginx/security-headers.conf
COPY --from=build /app/dist /usr/share/nginx/html

USER 10001:10001
EXPOSE 8080 8081
# Skip the base image's entrypoint scripts: they rewrite files under /etc/nginx at start-up,
# which fails on the read-only root filesystem this image is designed for.
ENTRYPOINT []
CMD ["nginx", "-g", "daemon off;"]
