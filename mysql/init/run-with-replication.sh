#!/bin/bash
set -euo pipefail

# Lanzamos el script de bootstrap en segundo plano (&) para que no bloquee
# el arranque de MySQL. El bootstrap creará el usuario de replicación, esperará
# al nodo peer y configurará CHANGE REPLICATION SOURCE TO + START REPLICA.
/bin/bash /opt/mysql-init/bootstrap-node.sh &

# Reemplazamos este proceso por el entrypoint oficial de la imagen Docker de MySQL
# para que mysqld se ejecute en primer plano como proceso principal del contenedor.
exec /usr/local/bin/docker-entrypoint.sh "$@"
