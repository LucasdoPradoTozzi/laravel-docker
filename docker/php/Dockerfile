# syntax=docker/dockerfile:1
#
# Targets:
#   dev  - development image (code is bind-mounted, runs as your host UID/GID)
#   prod - immutable PHP-FPM image with code, vendor and built assets (no .env inside)
#   web  - nginx image serving /public and proxying PHP to the prod image
#
ARG PHP_VERSION=8.4
ARG NODE_VERSION=22

############################################
# base: PHP + extensions (shared by all)
############################################
FROM php:${PHP_VERSION}-fpm AS base

RUN apt-get update && apt-get install -y --no-install-recommends \
        libpng-dev libjpeg62-turbo-dev libfreetype6-dev \
        libonig-dev libxml2-dev libzip-dev libpq-dev \
        unzip jpegoptim optipng pngquant gifsicle \
    && docker-php-ext-configure gd --enable-gd --with-freetype --with-jpeg \
    && docker-php-ext-install -j"$(nproc)" pdo_pgsql pgsql mbstring exif pcntl bcmath gd xml zip opcache \
    && pecl install redis && docker-php-ext-enable redis \
    && rm -rf /var/lib/apt/lists/* /tmp/pear

WORKDIR /var/www/html

############################################
# dev
############################################
FROM base AS dev

ARG HOST_UID=1000
ARG HOST_GID=1000

RUN apt-get update && apt-get install -y --no-install-recommends git curl zip \
    && rm -rf /var/lib/apt/lists/*

COPY --from=composer:2 /usr/bin/composer /usr/bin/composer

# User matching the host user, so files created in the bind mount belong to you.
# -o allows UID/GID that already exist in the image (e.g. macOS GID 20).
RUN groupadd -o -g "${HOST_GID}" app \
    && useradd -o -m -u "${HOST_UID}" -g "${HOST_GID}" -s /bin/bash app

COPY docker/php/conf.d/opcache.dev.ini /usr/local/etc/php/conf.d/zz-opcache.ini
COPY --chmod=755 docker/php/entrypoint.dev.sh /usr/local/bin/entrypoint

USER app
ENTRYPOINT ["entrypoint"]
CMD ["php-fpm"]

############################################
# vendor: production composer deps (arch-independent, built natively)
############################################
FROM --platform=$BUILDPLATFORM composer:2 AS vendor
WORKDIR /app
COPY composer.json composer.lock ./
RUN composer install --no-dev --no-scripts --no-autoloader --prefer-dist \
        --no-interaction --ignore-platform-reqs
COPY . .
RUN composer dump-autoload --no-dev --optimize --no-scripts

############################################
# assets: vite build (arch-independent, built natively)
############################################
FROM --platform=$BUILDPLATFORM node:${NODE_VERSION}-alpine AS assets
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci
COPY . .
COPY --from=vendor /app/vendor ./vendor
RUN npm run build

############################################
# prod
############################################
FROM base AS prod

ENV APP_ENV=production \
    APP_DEBUG=false \
    LOG_CHANNEL=stderr

RUN mv "$PHP_INI_DIR/php.ini-production" "$PHP_INI_DIR/php.ini"
COPY docker/php/conf.d/opcache.prod.ini /usr/local/etc/php/conf.d/zz-opcache.ini
COPY --chmod=755 docker/php/entrypoint.prod.sh /usr/local/bin/entrypoint

COPY --chown=www-data:www-data . .
COPY --from=vendor --chown=www-data:www-data /app/vendor ./vendor
COPY --from=assets --chown=www-data:www-data /app/public/build ./public/build

USER www-data

# Things that do NOT depend on runtime env can be done at build time.
# config/route/view caching happens in the entrypoint, when the real env exists.
RUN php artisan package:discover --ansi \
    && php artisan storage:link

ENTRYPOINT ["entrypoint"]
CMD ["php-fpm"]

############################################
# web: nginx with the public/ folder baked in
############################################
FROM nginx:1.27-alpine AS web

ENV PHP_FPM_HOST=app \
    PHP_FPM_PORT=9000

COPY docker/nginx/default.conf.template /etc/nginx/templates/default.conf.template
COPY --from=prod /var/www/html/public /var/www/html/public
