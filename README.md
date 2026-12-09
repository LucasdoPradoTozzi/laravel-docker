# Laravel Docker Starter

Laravel 12 / PHP 8.4 base project with:

- a **dev environment** (Docker Compose: PHP-FPM, Nginx, PostgreSQL, Redis, queue worker, scheduler)
- an **image builder** for production images (`amd64` + `arm64`, so they also run on a Raspberry Pi)

Running the production images is **not** part of this repo. A separate deploy repo pulls the images
(from GHCR or a local `.tar`) and supplies the runtime configuration.

## Requirements

- Docker with the Compose plugin (`docker compose`)
- `make`

## Development

```bash
git clone <this repo> my-project && cd my-project
make setup
```

`make setup` does the following:

1. copies `.env.example` to `.env`
2. sets `HOST_UID`/`HOST_GID` to your user (`id -u`/`id -g`)
3. builds the dev image
4. runs `composer install` and `key:generate`
5. starts the stack, runs the migrations and `storage:link`
6. builds the frontend assets

App: http://localhost:8000

### File permissions

The dev container runs as a user whose UID/GID **match your host user** (`HOST_UID`/`HOST_GID` in `.env`).
Files created by the container (vendor, logs, cache, generated classes) belong to you, and the
container can write to `storage/` and `bootstrap/cache` with no `chmod 777`.
If you change `HOST_UID`/`HOST_GID`, rebuild the image with `make build`.

### Commands

| Command | What it does |
|---|---|
| `make up` / `make down` | start / stop the stack |
| `make sh` | shell in the PHP container |
| `make artisan cmd="migrate"` | run artisan |
| `make composer cmd="require foo/bar"` | run composer |
| `make npm cmd="run dev"` | run npm (Node container, Vite on port 5173) |
| `make test` | run the test suite |
| `make restart` | restart app + queue + scheduler (the worker caches code, so restart it after changes) |
| `make logs` | follow the logs |

Services reach each other by service name: `DB_HOST=postgres`, `REDIS_HOST=redis`.

## Production images

`docker/php/Dockerfile` has these targets:

| Target | Image | Content |
|---|---|---|
| `dev` | local only | PHP + Composer. Code is bind-mounted |
| `prod` | `<IMAGE>-app` | PHP-FPM + code + `vendor` (no dev deps) + built assets. Runs as `www-data` |
| `web` | `<IMAGE>-web` | nginx + `public/`. Proxies PHP to `PHP_FPM_HOST:PHP_FPM_PORT` (default `app:9000`) |

### Build

```bash
make image                                  # build for this machine, load into local docker
make buildx-setup                           # one-time, before building for other architectures
make image-push TAG=v1.0.0                  # amd64 + arm64, push to the registry (docker login ghcr.io first)
make image-save TAG=v1.0.0                  # arm64 .tar files for a Raspberry Pi
#   then on the Pi: docker load -i app-v1.0.0.tar && docker load -i web-v1.0.0.tar
```

You can override `IMAGE` (default `ghcr.io/lucasdopradotozzi/laravel-docker`), `PLATFORMS`
(default `linux/amd64,linux/arm64`) and `PLATFORM`. For a 32-bit Raspberry Pi OS, use `linux/arm/v7`.

The GitHub Actions workflow in `.github/workflows/image.yml` builds and pushes both images to GHCR
(`amd64` + `arm64`) when you push a `v*` tag, or when you run it manually.

### Configuration (`.env`) in production

- The image **never contains a `.env`**: `.dockerignore` excludes every `.env*` file.
- All configuration is passed **at runtime** as environment variables, for example with `env_file:` in the deploy repo's compose file, or with Kubernetes/Swarm secrets. Laravel reads real env vars when no `.env` file exists.
- When a container starts, the entrypoint runs `php artisan optimize` (config/route/view/event cache), so the cache is built from the **real runtime env**. Never run `config:cache` at build time: it would bake in empty values.

Runtime variables for the `app` image:

| Variable | Notes |
|---|---|
| `APP_KEY`, `APP_URL`, `DB_*`, `REDIS_*`, … | your normal Laravel config |
| `RUN_MIGRATIONS=true` | runs `migrate --force` on start. Set it on **one** service only |
| `LARAVEL_OPTIMIZE=false` | skip `php artisan optimize` on start |

The image already sets `APP_ENV=production`, `APP_DEBUG=false` and `LOG_CHANNEL=stderr`.

The same `app` image runs any role through its command:

- `php-fpm` (default)
- `php artisan queue:work`
- `php artisan schedule:work`

The `web` image needs to reach the `app` service at `PHP_FPM_HOST:PHP_FPM_PORT`.
If you use the `public` disk, mount the same volume at `/var/www/html/storage/app/public` in both containers.

## License

MIT
