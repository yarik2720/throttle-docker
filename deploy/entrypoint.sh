#!/bin/sh
set -eu

cd /var/www/throttle

echo "ServerName ${THROTTLE_HOSTNAME:-localhost}" > /etc/apache2/conf-enabled/throttle-servername.conf

mkdir -p cache dumps logs symbols/public symbols/microsoft symbols/mozilla
chown -R www-data:www-data cache dumps logs symbols

wait_for_mysql() {
  php -r '
    $deadline = time() + 120;
    do {
      try {
        new PDO(
          "mysql:host=".getenv("THROTTLE_DB_HOST").";dbname=".getenv("THROTTLE_DB_NAME").";charset=utf8",
          getenv("THROTTLE_DB_USER"),
          getenv("THROTTLE_DB_PASSWORD")
        );
        exit(0);
      } catch (Exception $e) {
        sleep(2);
      }
    } while (time() < $deadline);
    fwrite(STDERR, "MySQL is not ready\n");
    exit(1);
  '
}

console() {
  su -s /bin/sh www-data -c "php app/console.php $*"
}

wait_for_mysql

if [ "${RUN_MIGRATIONS:-0}" = "1" ]; then
  console "migrations:migrate --no-interaction"
fi

case "${1:-apache}" in
  apache)
    exec apache2-foreground
    ;;
  worker)
    while true; do
      console "crash:clean" || true
      console "crash:process -l ${CRASH_PROCESS_LIMIT:-250} -u" || true
      sleep 60
    done
    ;;
  scheduler)
    tick=0
    while true; do
      if [ $((tick % 60)) -eq 0 ]; then
        console "user:update" || true
      fi
      if [ $((tick % 180)) -eq 0 ]; then
        console "symbols:update" || true
      fi
      if [ $((tick % 1440)) -eq 0 ]; then
        console "symbols:download -l 25" || true
        console "symbols:mozilla:download" || true
      fi
      tick=$((tick + 1))
      sleep 60
    done
    ;;
  *)
    exec "$@"
    ;;
esac
