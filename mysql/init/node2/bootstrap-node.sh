#!/bin/bash
set -euo pipefail

/bin/bash /opt/mysql-init/common/01-create-repl-user.sh
/bin/bash /opt/mysql-init/common/02-wait-peer.sh
/bin/bash /opt/mysql-init/common/03-configure-replication.sh
