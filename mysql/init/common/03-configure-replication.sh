#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=/dev/null
source "${SCRIPT_DIR}/lib.sh"

wait_for_local_mysql
wait_for_peer_mysql
wait_for_peer_replication_user

mysql_local <<SQL
STOP REPLICA;
RESET REPLICA ALL;
CHANGE REPLICATION SOURCE TO
  SOURCE_HOST='${PEER_HOST}',
  SOURCE_PORT=${PEER_PORT},
  SOURCE_USER='${REPL_USER}',
  SOURCE_PASSWORD='${REPL_PASSWORD}',
  SOURCE_AUTO_POSITION=1,
  GET_SOURCE_PUBLIC_KEY=1,
  SOURCE_CONNECT_RETRY=10;
START REPLICA;
SQL

mysql_local -e "SHOW REPLICA STATUS\\G" || true

echo "Replication configured on ${NODE_NAME} using peer ${PEER_HOST}:${PEER_PORT}"
