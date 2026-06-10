#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=/dev/null
source "${SCRIPT_DIR}/lib.sh"

# Esperamos a que el servidor MySQL local esté completamente listo
# antes de intentar conectarnos para crear el usuario.
wait_for_local_mysql

# Creamos el usuario de replicación si no existe, aseguramos su
# password y le otorgamos los permisos mínimos necesarios:
#   REPLICATION SLAVE  - permite al peer conectarse como replica
#   REPLICATION CLIENT - permite ejecutar SHOW REPLICA STATUS, etc.
mysql_local <<SQL
CREATE USER IF NOT EXISTS '${REPL_USER}'@'%' IDENTIFIED WITH mysql_native_password BY '${REPL_PASSWORD}';
ALTER USER '${REPL_USER}'@'%' IDENTIFIED WITH mysql_native_password BY '${REPL_PASSWORD}';
GRANT REPLICATION SLAVE, REPLICATION CLIENT ON *.* TO '${REPL_USER}'@'%';
FLUSH PRIVILEGES;
SQL

echo "Replication user ensured on ${NODE_NAME}"
