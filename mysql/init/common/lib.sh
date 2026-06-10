#!/bin/bash
set -euo pipefail

mysql_local() {
  mysql --protocol=socket -uroot -p"${MYSQL_ROOT_PASSWORD}" "$@"
}

wait_for_local_mysql() {
  local retries="${MYSQL_CONNECT_RETRIES:-60}"
  local delay="${MYSQL_CONNECT_DELAY:-2}"
  local attempt=1

  until mysqladmin --protocol=socket ping -uroot -p"${MYSQL_ROOT_PASSWORD}" --silent >/dev/null 2>&1; do
    if [ "${attempt}" -ge "${retries}" ]; then
      echo "Local MySQL did not become ready after ${retries} attempts" >&2
      return 1
    fi

    echo "Waiting for local MySQL (${attempt}/${retries})"
    attempt=$((attempt + 1))
    sleep "${delay}"
  done
}

wait_for_peer_mysql() {
  local host="${PEER_HOST}"
  local port="${PEER_PORT:-3306}"
  local retries="${MYSQL_CONNECT_RETRIES:-60}"
  local delay="${MYSQL_CONNECT_DELAY:-2}"
  local attempt=1

  until mysqladmin ping -h"${host}" -P"${port}" -u"${REPL_USER}" -p"${REPL_PASSWORD}" --silent >/dev/null 2>&1; do
    if [ "${attempt}" -ge "${retries}" ]; then
      echo "Peer MySQL ${host}:${port} did not become reachable after ${retries} attempts" >&2
      return 1
    fi

    echo "Waiting for peer MySQL ${host}:${port} (${attempt}/${retries})"
    attempt=$((attempt + 1))
    sleep "${delay}"
  done
}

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
