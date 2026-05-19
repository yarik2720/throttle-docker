FROM php:5.6-apache

ENV COMPOSER_ALLOW_SUPERUSER=1
WORKDIR /var/www/throttle

RUN set -eux; \
    dpkg --add-architecture i386; \
    { \
        echo 'Acquire::Check-Valid-Until "false";'; \
        echo 'Acquire::AllowInsecureRepositories "true";'; \
        echo 'Acquire::AllowDowngradeToInsecureRepositories "true";'; \
    } > /etc/apt/apt.conf.d/99legacy-archives; \
    sed -ri 's/deb.debian.org|security.debian.org/archive.debian.org/g; /stretch-updates/d' /etc/apt/sources.list || true; \
    sed -ri 's#^deb http://#deb [trusted=yes] http://#' /etc/apt/sources.list || true; \
    echo 'deb [trusted=yes] http://archive.debian.org/debian bullseye main' > /etc/apt/sources.list.d/bullseye-libstdcxx.list; \
    { \
        echo 'Package: *'; \
        echo 'Pin: release n=bullseye'; \
        echo 'Pin-Priority: -10'; \
        echo; \
        echo 'Package: gcc-10-base libgcc-s1 libstdc++6'; \
        echo 'Pin: release n=bullseye'; \
        echo 'Pin-Priority: 990'; \
    } > /etc/apt/preferences.d/bullseye-libstdcxx; \
    apt-get update; \
    apt-get install -y --allow-unauthenticated --no-install-recommends \
        ca-certificates \
        curl \
        git \
        unzip \
        libcurl4-openssl-dev \
        libgmp-dev \
        zlib1g-dev \
        libc6:i386 \
        zlib1g:i386 \
        cabextract \
        wine \
    ; \
    apt-get install -y --allow-unauthenticated --no-install-recommends -t bullseye \
        gcc-10-base \
        libgcc-s1 \
        libstdc++6 \
        gcc-10-base:i386 \
        libgcc-s1:i386 \
        libstdc++6:i386 \
    ; \
    if [ ! -e /usr/include/gmp.h ] && [ -e /usr/include/x86_64-linux-gnu/gmp.h ]; then \
        ln -s /usr/include/x86_64-linux-gnu/gmp.h /usr/include/gmp.h; \
    fi; \
    docker-php-ext-install bcmath curl gmp mbstring pdo_mysql zip; \
    printf "\n" | pecl install redis-2.2.8; \
    printf "\n" | pecl install apcu-4.0.11; \
    docker-php-ext-enable redis apcu; \
    a2enmod rewrite remoteip headers; \
    rm -rf /var/lib/apt/lists/*

COPY throttle/ /var/www/throttle/
COPY deploy/config.php /var/www/throttle/app/config.php
COPY deploy/php.ini /usr/local/etc/php/conf.d/throttle.ini
COPY deploy/apache.conf /etc/apache2/sites-available/000-default.conf
COPY deploy/entrypoint.sh /usr/local/bin/throttle-entrypoint

RUN set -eux; \
    curl -fsSL https://getcomposer.org/download/1.10.27/composer.phar -o /usr/local/bin/composer; \
    chmod +x /usr/local/bin/composer /usr/local/bin/throttle-entrypoint app/console.php bin/*; \
    composer install --no-dev --prefer-dist --no-interaction --classmap-authoritative; \
    mkdir -p cache dumps logs symbols/public symbols/microsoft symbols/mozilla; \
    chown -R www-data:www-data cache dumps logs symbols

EXPOSE 80
ENTRYPOINT ["throttle-entrypoint"]
CMD ["apache"]
