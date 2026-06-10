#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=/dev/null
source "${SCRIPT_DIR}/lib.sh"

# Esperamos a que el servidor MySQL del peer responda (ping por TCP).
wait_for_peer_mysql

# Esperamos a que el usuario repl_user exista en el peer y pueda
# autenticarse (SELECT 1). Esto asegura que el peer ya ejecutó
# su propio 01-create-repl-user.sh.
wait_for_peer_replication_user

echo "Peer ${PEER_HOST}:${PEER_PORT} is reachable from ${NODE_NAME}"
