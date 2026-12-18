FROM php:8.3-fpm-alpine AS php-base

# Use the latest patched Alpine packages from the base image's release branch.
# PHPIZE_DEPS is a space-separated list supplied by the PHP base image.
# pcntl lets the relay finish its current row on SIGTERM.
# hadolint ignore=DL3018,SC2086
RUN apk upgrade --no-cache \
    && apk add --no-cache libpq \
    && apk add --no-cache --virtual .php-build-deps $PHPIZE_DEPS libpq-dev \
    && docker-php-ext-install -j"$(nproc)" pdo_pgsql opcache pcntl \
    && pecl install apcu \
    && docker-php-ext-enable apcu \
    && apk del .php-build-deps \
    && rm -rf /tmp/pear

FROM php-base AS vendor

COPY --from=composer:2 /usr/bin/composer /usr/local/bin/composer
WORKDIR /app
COPY composer.json composer.lock ./
RUN COMPOSER_ALLOW_SUPERUSER=1 composer install --no-dev --no-interaction --no-progress --prefer-dist --no-scripts --no-autoloader

COPY . .
# No route:cache here: routes/internal.php picks the /ready and /metrics handlers from
# SERVICE_NAME at runtime, and one image serves both the API and the relay.
RUN COMPOSER_ALLOW_SUPERUSER=1 composer dump-autoload --no-dev --classmap-authoritative --no-interaction --no-scripts \
    && php artisan package:discover --no-interaction \
    && php artisan event:cache --no-interaction \
    && rm -r docker \
    && chmod -R a-w /app

FROM php-base AS runtime

# Rebuilt on 18 Dec 2026 to pick up the busybox fix (CVE-2026-124747); php-base runs apk upgrade.
# hadolint ignore=DL3018
RUN apk add --no-cache nginx supervisor \
    && addgroup -S -g 10001 seatly \
    && adduser -S -D -H -u 10001 -G seatly seatly \
    && mv "$PHP_INI_DIR/php.ini-production" "$PHP_INI_DIR/php.ini"

WORKDIR /app
COPY --from=vendor /app /app
COPY docker/prod/php.ini /usr/local/etc/php/conf.d/zz-seatly.ini
COPY docker/prod/php-fpm.conf /usr/local/etc/php-fpm-seatly.conf
COPY docker/prod/nginx.conf docker/prod/nginx-relay.conf docker/prod/fastcgi.conf /etc/nginx/
COPY docker/prod/supervisord.conf docker/prod/supervisord-relay.conf docker/prod/stop-on-failure.sh /etc/supervisor/

ENV APP_ENV=production \
    APP_DEBUG=false \
    LOG_CHANNEL=stderr \
    SERVICE_NAME=booking-service \
    MANAGEMENT_PORT=8081 \
    SESSION_DRIVER=array \
    CACHE_STORE=array \
    QUEUE_CONNECTION=sync \
    METRICS_STORAGE=apcu \
    PHP_FPM_MAX_CHILDREN=4

USER 10001:10001
EXPOSE 8080 8081
# API mode by default. Relay mode: /usr/bin/supervisord -c /etc/supervisor/supervisord-relay.conf
CMD ["/usr/bin/supervisord", "-c", "/etc/supervisor/supervisord.conf"]
