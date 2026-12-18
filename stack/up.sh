#!/usr/bin/env bash
# Builds and starts the whole system, each service in its own repo's Docker
# setup, then waits until every service answers:
#   auth http://localhost:4000, storage :3000 (+ S3 :9090), gateway :8080,
#   frontend http://localhost:5173, and with WITH_OBSERVABILITY=1 Grafana :3001.
# See env.sh for where the repos are expected and how to override them.
set -euo pipefail
# shellcheck source=stack/env.sh
source "$(dirname "$0")/env.sh"

for service in "${SERVICES[@]}"; do
    dir=$(service_dir "$service")
    if [ ! -f "$dir/compose.yaml" ]; then
        echo "No compose.yaml for $service in $dir. Check it out there or set ${service^^}_DIR." >&2
        exit 1
    fi
done

# auth signs tokens and encrypts TOTP secrets with keys from its .env. Create
# throwaway ones when the checkout has none; an existing .env is left alone.
if [ ! -f "$AUTH_DIR/.env" ]; then
    echo "Creating local keys in $AUTH_DIR/.env"
    (
        cd "$AUTH_DIR"
        bun install --frozen-lockfile --ignore-scripts >/dev/null
        # Write to a temporary file first: an empty .env left by a failed
        # generator would make later runs skip this step.
        {
            bun scripts/gen-key.ts
            bun scripts/gen-mfa-key.ts
        } >.env.stack-tmp && mv .env.stack-tmp .env
    )
fi

for service in "${SERVICES[@]}"; do
    echo "Starting $service"
    compose "$service" up --detach --build --wait
done

# Waits until a URL answers with the given status (up to 2 minutes).
wait_for() {
    local name=$1 url=$2 expected=$3 status=
    for _ in $(seq 1 120); do
        status=$(curl -s -o /dev/null -w '%{http_code}' "$url" || true)
        if [ "$status" = "$expected" ]; then
            echo "$name is up ($url)"
            return 0
        fi
        sleep 1
    done
    echo "$name did not answer $expected at $url (last: $status)" >&2
    return 1
}

wait_for auth http://localhost:4000/.well-known/jwks.json 200
# No token: storage answers 401, which proves it is up and checking auth.
wait_for storage http://localhost:3000/files 401
wait_for gateway http://localhost:8080/health 200
wait_for frontend http://localhost:5173/login 200
if [ "${WITH_OBSERVABILITY:-0}" = "1" ]; then
    wait_for grafana http://localhost:3001/api/health 200
fi
