# shellcheck shell=bash
# Shared by up.sh, down.sh and logs.sh: where each repo is checked out, which
# stacks to start, and how to run docker compose for each one.
#
# Folders: each repo is expected next to Blob_infra. Override with AUTH_DIR,
# STORAGE_DIR, GATEWAY_DIR, FRONTEND_DIR and OBSERVABILITY_DIR.
#
# WITH_OBSERVABILITY=1 also starts Loki, Alloy and Grafana (Blob_observability).
#
# STACK_OVERRIDES=<dir>: for each stack, <dir>/<name>.override.yaml is added on
# top of that repo's compose.yaml when it exists (Blob_e2e uses this for its
# small upload limits).

STACK_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
INFRA_ROOT=$(dirname "$STACK_DIR")
REPOS_ROOT=$(dirname "$INFRA_ROOT")

AUTH_DIR=${AUTH_DIR:-$REPOS_ROOT/Blob_auth}
STORAGE_DIR=${STORAGE_DIR:-$REPOS_ROOT/Blob_storage}
GATEWAY_DIR=${GATEWAY_DIR:-$REPOS_ROOT/Blob_api_gateway}
FRONTEND_DIR=${FRONTEND_DIR:-$REPOS_ROOT/Blob_frontend}
OBSERVABILITY_DIR=${OBSERVABILITY_DIR:-$REPOS_ROOT/Blob_observability}
STACK_OVERRIDES=${STACK_OVERRIDES:-}

# Start order: auth creates the shared "blob-storage" network the others join,
# so it goes first and, in down.sh, last.
SERVICES=(auth)
if [ "${WITH_OBSERVABILITY:-0}" = "1" ]; then
    SERVICES+=(observability)
fi
SERVICES+=(storage gateway frontend)

service_dir() {
    case "$1" in
        auth) echo "$AUTH_DIR" ;;
        storage) echo "$STORAGE_DIR" ;;
        gateway) echo "$GATEWAY_DIR" ;;
        frontend) echo "$FRONTEND_DIR" ;;
        observability) echo "$OBSERVABILITY_DIR" ;;
        *)
            echo "Unknown stack: $1" >&2
            return 1
            ;;
    esac
}

# docker compose for one stack: its repo's compose.yaml, plus
# $STACK_OVERRIDES/<name>.override.yaml when there is one.
compose() {
    local service=$1
    shift
    local dir
    dir=$(service_dir "$service")
    local files=(-f "$dir/compose.yaml")
    if [ -n "$STACK_OVERRIDES" ] && [ -f "$STACK_OVERRIDES/$service.override.yaml" ]; then
        files+=(-f "$STACK_OVERRIDES/$service.override.yaml")
    fi
    docker compose --project-directory "$dir" "${files[@]}" "$@"
}
