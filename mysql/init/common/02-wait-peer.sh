#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=/dev/null
source "${SCRIPT_DIR}/lib.sh"

wait_for_peer_mysql
wait_for_peer_replication_user

echo "Peer ${PEER_HOST}:${PEER_PORT} is reachable from ${NODE_NAME}"
