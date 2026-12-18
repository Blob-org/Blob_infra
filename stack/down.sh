#!/usr/bin/env bash
# Stops the whole system and deletes its data (databases, Kafka, S3Mock and
# Loki volumes), so the next start is clean. Stops in reverse order: auth owns
# the shared network. Stacks that aren't checked out are skipped.
set -euo pipefail
# shellcheck source=stack/env.sh
source "$(dirname "$0")/env.sh"

for ((i = ${#SERVICES[@]} - 1; i >= 0; i--)); do
    service=${SERVICES[i]}
    if [ -f "$(service_dir "$service")/compose.yaml" ]; then
        compose "$service" down --volumes --remove-orphans
    fi
done
