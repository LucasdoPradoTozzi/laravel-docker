#!/bin/sh
set -e

# Runtime configuration comes from real environment variables (env_file,
# Kubernetes secrets, etc). There is no .env inside the image.

# Cache config/routes/views/events now that the real environment exists.
# Never do this at build time: it would bake empty values into the cache.
if [ "${LARAVEL_OPTIMIZE:-true}" = "true" ]; then
    php artisan optimize
fi

# Enable on ONE service only (e.g. the app), never on queue/scheduler replicas.
if [ "${RUN_MIGRATIONS:-false}" = "true" ]; then
    php artisan migrate --force
fi

exec "$@"
