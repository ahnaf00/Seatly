FROM php:8.3-cli

RUN apt-get update \
    && apt-get install -y --no-install-recommends libpq-dev unzip git \
    && docker-php-ext-install pdo_pgsql pcntl \
    && pecl install apcu \
    && docker-php-ext-enable apcu \
    && echo 'apc.enable_cli=1' > /usr/local/etc/php/conf.d/apcu-cli.ini \
    && rm -rf /var/lib/apt/lists/*

COPY --from=composer:2 /usr/bin/composer /usr/local/bin/composer
WORKDIR /app
CMD ["bash", "docker/dev/start.sh"]
