#syntax=docker/dockerfile:1.4

ARG UID=1000
ARG GID=1000

FROM php:8.4-fpm-alpine as app_php_build

# shadow - Adds commands: usermod, useradd, userdel, group
# coreutils - The basic file, shell and text manipulation utilities
# libpq-dev - PostgreSQL client library (development files)
# file - File type identification utility
# gettext - GNU locale utilities
RUN apk add --no-cache \
    micro shadow tar coreutils bash bash-completion \
    ca-certificates curl openssl \
    libpq-dev \
    acl \
    fcgi \
    file \
    gettext \
    git


# php extensions installer: https://github.com/mlocati/docker-php-extension-installer
COPY --from=mlocati/php-extension-installer:2.1.36 --link /usr/bin/install-php-extensions /usr/local/bin/

RUN install-php-extensions \
    pcntl apcu intl mbstring opcache zip gd \
    pdo pdo_pgsql pgsql \
    redis \
    soap \
    xdebug

FROM app_php_build as app_php

# envirenment & context
ENV APP_DIR=/app/php
ENV APP_ENV=prod
ENV APP_DEBUG=0

# allow to define custom UID and GID for www-data user, useful in development to make it match the host user
ARG UID
ARG GID
RUN <<USER
    echo www-data uid=$UID gid=$GID
    usermod --uid=$UID  www-data
    groupmod --gid=$GID www-data
USER

# disable xdebug by default
RUN rm /usr/local/etc/php/conf.d/docker-php-ext-xdebug.ini

# ini files
# $PHP_INI_DIR == /usr/local/etc/php
RUN mv "$PHP_INI_DIR/php.ini-production" "$PHP_INI_DIR/php.ini"
COPY --link ini/app.ini $PHP_INI_DIR/conf.d/
COPY --link ini/app.prod.ini $PHP_INI_DIR/conf.d/
# php -i output about .ini files location:
#Configuration File (php.ini) Path => /usr/local/etc/php
#Loaded Configuration File => /usr/local/etc/php/php.ini
#Scan this dir for additional .ini files => /usr/local/etc/php/conf.d

# healthcheck setup
COPY --link --chmod=755 docker/docker-healthcheck /usr/local/bin/docker-healthcheck
COPY --link php-fpm.d/ping-for-docker.conf /usr/local/etc/php-fpm.d/ping-for-docker.conf
HEALTHCHECK --interval=10s --timeout=3s --retries=3 CMD ["docker-healthcheck"]

# make php errors shown in docker logs
RUN mkdir -p /var/log/php/ && ln -sf /dev/stderr /var/log/php/error.log

# install composer
COPY --from=composer/composer:2-bin --link /composer /usr/bin/composer
RUN mkdir /home/www-data/.composer && chown www-data:www-data /home/www-data/.composer

# allow to define enabled mods in docker-compose file
COPY --link --chmod=755 docker/docker-entrypoint docker/docker-php-ext-enable-wrapper /usr/local/bin/
ONBUILD ARG PHP_MOD_ENABLED
ONBUILD RUN docker-php-ext-enable-wrapper

# allow to define www-data uid and gid in docker-compose file
#ONBUILD ARG UID=1000
#ONBUILD ARG GID=1000
#ONBUILD RUN groupmod --gid=$GID www-data && usermod --uid=$UID  www-data

# app setup
RUN mkdir -p /app/php/var/{build,cache,log} && chown -R www-data:www-data /app/php/var

# shell setting for better experience
COPY --link bettershell.sh /etc/profile.d/99.bettershell.sh
ENV ENV="/etc/profile.d/99.bettershell.sh"
ENV LANG ru_RU.UTF-8


WORKDIR ${APP_DIR}


###> recipes ###
###< recipes ###

ENTRYPOINT ["docker-entrypoint"]
CMD ["php-fpm"]


# Dev image
FROM app_php AS app_php_dev

ENV APP_ENV=dev APP_DEBUG=1 XDEBUG_MODE=off
RUN mkdir -p /app/php/var/cache/dev
VOLUME /app/php/var/cache

RUN rm "$PHP_INI_DIR/conf.d/app.prod.ini"; \
	mv "$PHP_INI_DIR/php.ini" "$PHP_INI_DIR/php.ini-production"; \
	mv "$PHP_INI_DIR/php.ini-development" "$PHP_INI_DIR/php.ini"

COPY --link ini/app.dev.ini $PHP_INI_DIR/conf.d/
