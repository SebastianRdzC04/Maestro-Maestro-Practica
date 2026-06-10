#!/bin/bash
set -euo pipefail

# ---------------------------------------------------------------
# Función: mysql_local
# Ejecuta comandos mysql conectándose vía socket Unix al servidor
# local. Usa --protocol=socket para evitar autenticación por red
# y garantizar que siempre hablamos con el MySQL del mismo contenedor.
# ---------------------------------------------------------------
mysql_local() {
  mysql --protocol=socket -uroot -p"${MYSQL_ROOT_PASSWORD}" "$@"
}

# ---------------------------------------------------------------
# Función: wait_for_local_mysql
# Espera (con reintentos) a que el servidor MySQL local esté listo
# y acepte conexiones con la contraseña root.
# Usa mysql -e "SELECT 1" en vez de mysqladmin ping porque
# mysqladmin ping devuelve 0 aunque la contraseña sea incorrecta
# (solo verifica que el proceso mysqld esté vivo). Esto causaba
# que el script continuara antes de que el entrypoint de Docker
# hubiera configurado MYSQL_ROOT_PASSWORD en el servidor temporal.
# Parámetros vía variables de entorno:
#   MYSQL_CONNECT_RETRIES (default: 60) - número de intentos
#   MYSQL_CONNECT_DELAY   (default: 2)  - segundos entre intentos
# ---------------------------------------------------------------
wait_for_local_mysql() {
  local retries="${MYSQL_CONNECT_RETRIES:-60}"
  local delay="${MYSQL_CONNECT_DELAY:-2}"
  local attempt=1

  until mysql --protocol=socket -uroot -p"${MYSQL_ROOT_PASSWORD}" -e "SELECT 1" >/dev/null 2>&1; do
    if [ "${attempt}" -ge "${retries}" ]; then
      echo "Local MySQL did not become ready after ${retries} attempts" >&2
      return 1
    fi

    echo "Waiting for local MySQL (${attempt}/${retries})"
    attempt=$((attempt + 1))
    sleep "${delay}"
  done
}

# ---------------------------------------------------------------
# Función: wait_for_peer_mysql
# Espera (con reintentos) a que el servidor MySQL del nodo peer
# esté alcanzable por red y acepte conexiones con las credenciales
# del usuario de replicación.
# Usa mysql -e "SELECT 1" en vez de mysqladmin ping para evitar
# el falso positivo cuando el servidor está vivo pero el usuario
# repl_user aún no existe en el peer.
# Parámetros vía variables de entorno:
#   PEER_HOST    - IP o nombre del nodo peer
#   PEER_PORT    - puerto del peer (default: 3306)
#   REPL_USER    - usuario de replicación
#   REPL_PASSWORD - password del usuario de replicación
# ---------------------------------------------------------------
wait_for_peer_mysql() {
  local host="${PEER_HOST}"
  local port="${PEER_PORT:-3306}"
  local retries="${MYSQL_CONNECT_RETRIES:-60}"
  local delay="${MYSQL_CONNECT_DELAY:-2}"
  local attempt=1

  until mysql -h"${host}" -P"${port}" -u"${REPL_USER}" -p"${REPL_PASSWORD}" -e "SELECT 1" >/dev/null 2>&1; do
    if [ "${attempt}" -ge "${retries}" ]; then
      echo "Peer MySQL ${host}:${port} did not become reachable after ${retries} attempts" >&2
      return 1
    fi

    echo "Waiting for peer MySQL ${host}:${port} (${attempt}/${retries})"
    attempt=$((attempt + 1))
    sleep "${delay}"
  done
}

# ---------------------------------------------------------------
# Función: wait_for_peer_replication_user
# Espera (con reintentos) a que el usuario de replicación exista
# y pueda autenticarse exitosamente en el servidor MySQL del peer.
# Esto asegura que el peer ya ejecutó 01-create-repl-user.sh.
# ---------------------------------------------------------------
wait_for_peer_replication_user() {
  local host="${PEER_HOST}"
  local port="${PEER_PORT:-3306}"
  local retries="${MYSQL_CONNECT_RETRIES:-60}"
  local delay="${MYSQL_CONNECT_DELAY:-2}"
  local attempt=1

  until mysql -h"${host}" -P"${port}" -u"${REPL_USER}" -p"${REPL_PASSWORD}" -e "SELECT 1" >/dev/null 2>&1; do
    if [ "${attempt}" -ge "${retries}" ]; then
      echo "Replication user on peer ${host}:${port} did not become ready after ${retries} attempts" >&2
      return 1
    fi

    echo "Waiting for peer replication credentials on ${host}:${port} (${attempt}/${retries})"
    attempt=$((attempt + 1))
    sleep "${delay}"
  done
}
