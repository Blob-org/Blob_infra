#!/usr/bin/env bash
# Saves each stack's container logs to $LOGS_DIR/<name>.log (default
# stack/logs), for debugging a failed run.
set -euo pipefail
# shellcheck source=stack/env.sh
source "$(dirname "$0")/env.sh"

LOGS_DIR=${LOGS_DIR:-$STACK_DIR/logs}
mkdir -p "$LOGS_DIR"
for service in "${SERVICES[@]}"; do
    compose "$service" logs --no-color --timestamps >"$LOGS_DIR/$service.log" 2>&1 || true
done
echo "Logs saved in $LOGS_DIR"
