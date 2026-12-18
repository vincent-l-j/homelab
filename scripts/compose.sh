#!/bin/bash
# Run docker compose for a stack with the right env files.
# Usage: scripts/compose.sh <vpn|edge|nextcloud> <compose args...>
#   scripts/compose.sh vpn down
#   scripts/compose.sh edge logs -f
set -euo pipefail

cd "$(dirname "$0")/.."

if [ $# -lt 2 ]; then
    echo "Usage: $0 <vpn|edge|nextcloud> <compose args...>" >&2
    exit 1
fi

stack=$1
shift

case "$stack" in
vpn) env_files=(--env-file .env --env-file vpn/.env) ;;
edge) env_files=(--env-file .env) ;;
nextcloud) env_files=(--env-file .env --env-file nextcloud/.env) ;;
monitoring) env_files=(--env-file .env --env-file monitoring/.env) ;;
*)
    echo "Unknown stack: $stack (expected vpn, edge or nextcloud)" >&2
    exit 1
    ;;
esac

exec docker compose "${env_files[@]}" -f "$stack/compose.yaml" "$@"
