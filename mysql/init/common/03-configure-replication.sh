#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=/dev/null
source "${SCRIPT_DIR}/lib.sh"

# Esperamos a que MySQL local esté listo por si este script se
# ejecuta antes de que mysqld termine de arrancar.
wait_for_local_mysql

# Esperamos al peer y a que repl_user esté disponible en él
# (redundante si ya lo hizo 02-wait-peer.sh, pero es una doble
# verificación que aporta robustez ante condiciones de carrera).
wait_for_peer_mysql
wait_for_peer_replication_user

# Configuramos la replicación con GTID (SOURCE_AUTO_POSITION=1).
# El flujo es: detener réplica actual → limpiar configuración previa
# → indicar source, puerto, credenciales y autoposición GTID →
# iniciar la réplica.
# GET_SOURCE_PUBLIC_KEY=1 permite el handshake de autenticación
# cuando se usa caching_sha2_password (MySQL 8 por defecto).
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

# Mostramos el estado de la réplica para verificarlo en los logs.
mysql_local -e "SHOW REPLICA STATUS\\G" || true

echo "Replication configured on ${NODE_NAME} using peer ${PEER_HOST}:${PEER_PORT}"
