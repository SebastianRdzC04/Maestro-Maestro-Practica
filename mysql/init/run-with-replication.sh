#!/bin/bash
set -euo pipefail

/bin/bash /opt/mysql-init/bootstrap-node.sh &

exec /usr/local/bin/docker-entrypoint.sh "$@"
