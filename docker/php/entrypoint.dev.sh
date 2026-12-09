#!/bin/sh
set -e

# Make sure Laravel's writable dirs exist (they are gitignored / may be missing).
if ! mkdir -p storage/app/public storage/framework/cache/data storage/framework/sessions \
              storage/framework/testing storage/framework/views storage/logs bootstrap/cache 2>/dev/null \
   || [ ! -w storage ] || [ ! -w bootstrap/cache ]; then
    echo "WARNING: container user $(id -u):$(id -g) cannot write to storage/ or bootstrap/cache." >&2
    echo "         Set HOST_UID/HOST_GID in .env to your 'id -u'/'id -g' and run: docker compose build" >&2
fi

exec "$@"
