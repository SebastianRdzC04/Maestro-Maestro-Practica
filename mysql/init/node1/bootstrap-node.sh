#!/bin/bash
set -euo pipefail

# Orquestador de bootstrap para el nodo 1.
# Ejecuta secuencialmente los 3 pasos necesarios para dejar la replicación
# maestro-maestro operativa.

# Paso 1: Crear (o asegurar) el usuario de replicación repl_user en MySQL local.
/bin/bash /opt/mysql-init/common/01-create-repl-user.sh
# Paso 2: Esperar a que el nodo peer (mysql-node2) esté accesible por red
#         y que el usuario repl_user exista y pueda autenticarse en él.
/bin/bash /opt/mysql-init/common/02-wait-peer.sh
# Paso 3: Configurar CHANGE REPLICATION SOURCE TO apuntando al peer
#         e iniciar la réplica (STOP REPLICA → RESET → CHANGE → START).
/bin/bash /opt/mysql-init/common/03-configure-replication.sh
