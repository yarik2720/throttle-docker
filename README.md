# throttle-docker

Docker Compose deployment for the legacy `yarik2720/throttle` crash reporting backend used by Accelerator crash reporting for SRCDS/game servers.

This repository is expected to be cloned as `throttle-docker`. The Compose project name is pinned to `throttle`, so containers, images, and volumes keep stable names such as `throttle-app-1`, `throttle-worker-1`, and `throttle_mysql_data` even if the checkout directory is different.

## Repository layout

The Docker wrapper lives in this repository. The patched Throttle application is cloned separately into `throttle/` at the repository root and is intentionally not committed here.

```text
throttle-docker/
|-- README.md
|-- .dockerignore
|-- .gitignore
|-- deploy/
|   |-- docker-compose.yml
|   |-- throttle.Dockerfile
|   |-- .env.example
|   |-- config.php
|   |-- apache.conf
|   |-- php.ini
|   `-- entrypoint.sh
`-- throttle/
    |-- app/
    |-- src/
    |-- web/
    `-- composer.json
```

Only `README.md`, `.dockerignore`, `.gitignore`, and `deploy/` should be part of this repository. Do not commit `throttle/`, `throttle-next/`, or `throttle-v4/`; they are local upstream checkouts.

## What is included

- `app`: Apache + PHP 5.6 web application.
- `worker`: background crash processing loop.
- `scheduler`: periodic user, symbol, and maintenance tasks.
- `mysql`: MySQL 5.7 database.
- `redis`: queue/cache/statistics storage.
- persistent volumes for database, dumps, symbols, cache, Redis data, and application logs.

The image intentionally uses legacy dependencies because upstream Throttle is an old PHP application. `libphutil` is installed from `phacility/libphutil` branch `legacy-2019`.

## Requirements

- Ubuntu Server 20.04 or newer.
- Docker Engine with the Compose v2 plugin.
- A reverse proxy in front of the stack, for example Angie or nginx.
- A public hostname, for example `crash.example.com`.

Install Docker on a clean Ubuntu server:

```bash
sudo apt-get update
sudo apt-get install -y ca-certificates curl git
curl -fsSL https://get.docker.com | sudo sh
sudo usermod -aG docker "$USER"
```

Log out and log back in after adding the user to the `docker` group.

## Installation

Clone this deployment repository:

```bash
git clone https://github.com/yarik2720/throttle-docker.git
cd throttle-docker
```

Clone the patched Throttle application into the `throttle` directory at the repository root:

```bash
git clone https://github.com/yarik2720/throttle.git throttle
```

Then enter the deployment directory:

```bash
cd deploy
```

Create the local environment file:

```bash
cp .env.example .env
nano .env
```

At minimum, change these values:

```env
MYSQL_PASSWORD=change_me_app_password
MYSQL_ROOT_PASSWORD=change_me_root_password
THROTTLE_HOSTNAME=crash.example.com
```

Start the stack:

```bash
docker compose up -d --build
```

Check that all services are healthy:

```bash
docker compose ps
docker compose logs --tail=100 app
```

The application listens on plain HTTP at `APP_BIND:APP_PORT`. By default this is `127.0.0.1:18080`, which is suitable when Angie/nginx runs on the same host.

## Environment

Common `.env` settings:

| Variable | Description |
| --- | --- |
| `APP_BIND` | Address published by Docker. Keep `127.0.0.1` when using a local reverse proxy. |
| `APP_PORT` | Published HTTP port. Default: `18080`. |
| `MYSQL_DATABASE` | Database name. Default: `throttle`. |
| `MYSQL_USER` | Database user. Default: `throttle`. |
| `MYSQL_PASSWORD` | Database password for the application user. |
| `MYSQL_ROOT_PASSWORD` | MySQL root password. |
| `THROTTLE_HOSTNAME` | Public hostname, without protocol. Example: `crash.example.com`. |
| `THROTTLE_DEBUG` | Use `0` in production. `1` enables verbose error output. |
| `THROTTLE_MAINTENANCE` | Set to `1` to put the application into maintenance mode. |
| `THROTTLE_STEAM_API_KEY` | Steam Web API key from `https://steamcommunity.com/dev/apikey`. |
| `THROTTLE_ADMINS` | Comma-separated SteamID64 values for administrators. |
| `THROTTLE_DEVELOPERS` | Comma-separated SteamID64 values for developers. |
| `THROTTLE_TRUSTED_PROXIES` | Comma-separated trusted reverse proxy IPs/CIDRs. |
| `THROTTLE_SYMBOL_STORES` | Enabled symbol stores. Default: `public,microsoft,mozilla`. |
| `CRASH_PROCESS_LIMIT` | Max crash reports processed by one worker pass. Default: `250`. |

Example admin/developer values:

```env
THROTTLE_ADMINS=76561198000000000,76561198000000001
THROTTLE_DEVELOPERS=76561198000000000
```

After changing `.env`, rebuilding the image is not required. Recreate the containers:

```bash
docker compose up -d --force-recreate
```

Rebuild only after changing `Dockerfile`, PHP code, Composer dependencies, or other files baked into the image:

```bash
docker compose up -d --build
```

## Reverse proxy

Keep Docker bound to localhost:

```env
APP_BIND=127.0.0.1
APP_PORT=18080
```

Minimal Angie/nginx upstream target:

```nginx
proxy_pass http://127.0.0.1:18080;
proxy_set_header Host $host;
proxy_set_header X-Real-IP $remote_addr;
proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
proxy_set_header X-Forwarded-Proto $scheme;
proxy_set_header X-Forwarded-Port $server_port;
client_max_body_size 1024m;
```

If the site is also behind Cloudflare, make sure your reverse proxy receives and forwards the real client address according to your Cloudflare setup. In `.env`, trust only your local proxy or Docker bridge network. For the default Docker bridge this is commonly:

```env
THROTTLE_TRUSTED_PROXIES=172.16.0.0/12
```

Do not use `0.0.0.0/0` as a trusted proxy range.

## Accelerator endpoints

Use these URLs in the Accelerator/game server crash reporter configuration:

```text
MinidumpUrl        http://crash.example.com/submit
MinidumpSymbolUrl  http://crash.example.com/symbols/submit
MinidumpBinaryUrl  http://crash.example.com/binary/submit
```

Replace `crash.example.com` with `THROTTLE_HOSTNAME`.

The legacy Accelerator plugin may not handle HTTP to HTTPS redirects correctly for upload endpoints. If you configure the plugin with `http://`, keep these paths available over plain HTTP at the reverse proxy layer:

- `/submit`
- `/symbols/submit`
- `/binary/submit`

All other browser traffic can still be redirected to HTTPS.

`/binary/submit` is kept as a compatibility stub and returns `Not implemented`, matching the historical public service behavior.

## Cloudflare notes

When the hostname is orange-clouded through Cloudflare:

- Disable global "Always Use HTTPS" for the crash upload paths, or create a redirect rule that excludes `/submit`, `/symbols/submit`, and `/binary/submit`.
- Avoid HSTS on the crash upload hostname if game servers must upload over plain HTTP.
- Increase upload/body size limits where your Cloudflare plan and proxy configuration allow it.
- For the most predictable crash uploads, DNS-only mode is simpler than proxying through Cloudflare.

## Operations

View service status and logs:

```bash
docker compose ps
docker compose logs -f app worker scheduler
```

Run useful console commands:

```bash
docker compose exec app php app/console.php migrations:status
docker compose exec app php app/console.php crash:stats
docker compose exec app php app/console.php symbols:stats
```

Inspect application logs:

```bash
docker compose exec app sh -lc 'tail -n 200 /var/www/throttle/logs/main.log'
```

Restart services:

```bash
docker compose restart app worker scheduler
```

Stop the stack without deleting data:

```bash
docker compose down
```

## Data and backups

Important persistent volumes:

- `throttle_mysql_data`: MySQL database.
- `throttle_redis_data`: Redis data.
- `throttle_throttle_dumps`: uploaded crash dumps.
- `throttle_throttle_symbols`: uploaded/downloaded symbols.
- `throttle_throttle_logs`: application logs.

Back up at least MySQL, dumps, and symbols. Crash dumps and symbols are not disposable cache.

## Updating

Pull repository changes and rebuild:

```bash
git pull
cd deploy
docker compose up -d --build
```

Database migrations run automatically in the `app` container on startup when `RUN_MIGRATIONS=1`.

## Troubleshooting

Check web health from the host:

```bash
curl -H "Host: crash.example.com" http://127.0.0.1:18080/
```

Test a crash dump upload:

```bash
curl -F upload_file_minidump=@/path/to/crash.dmp http://crash.example.com/submit
```

If `curl -X POST http://crash.example.com/submit` returns:

```text
A problem with your host is preventing crash reports from being generated.
```

that only means no minidump file was uploaded in the request.

If crash processing fails, inspect the app log and the worker log:

```bash
docker compose logs --tail=200 worker
docker compose exec app sh -lc 'tail -n 200 /var/www/throttle/logs/main.log'
```

If real client IPs are not shown in access logs, check:

- Angie/nginx forwards `X-Real-IP` and `X-Forwarded-For`.
- Apache `mod_remoteip` is enabled in the image.
- `THROTTLE_TRUSTED_PROXIES` contains the actual proxy address or Docker bridge CIDR.
- Docker is not published directly to the internet.

If `minidump_stackwalk` or `carburetor` fails, rebuild the image from the current Dockerfile. The image includes compatibility libraries needed by the legacy binaries.

## Security checklist

- Keep `APP_BIND=127.0.0.1` unless you intentionally expose the container directly.
- Put TLS, rate limits, request size limits, and access logs in Angie/nginx.
- Use strong MySQL passwords before first start.
- Keep `THROTTLE_DEBUG=0` in production.
- Do not trust every proxy address.

## AI assistance

Parts of this Docker deployment wrapper were prepared with AI assistance and manually reviewed.
