# MySQL 8.0 Maestro-Maestro con Docker

Este repositorio implementa una replicacion bidireccional MySQL 8.0 Maestro-Maestro con enfoque practico de infraestructura, separando dos escenarios:

1. Escenario 1: ambos contenedores en el mismo host con Docker Compose y red `bridge`.
2. Escenario 2: un contenedor por servidor fisico, comunicandose por IP fija dentro de la misma LAN.

La configuracion usa GTID, que en MySQL 8.0 es la opcion mas recomendable para automatizar replicacion porque evita depender de `MASTER_LOG_FILE` y `MASTER_LOG_POS` o de su equivalente moderno `SOURCE_LOG_FILE` y `SOURCE_LOG_POS`.

## 1. Topologia

### Escenario 1

```text
                    Docker network: mysql-mm-net (bridge)

    Host unico
    ├── mysql-node1  -> publica 3307 -> 3306
    └── mysql-node2  -> publica 3308 -> 3306

    mysql-node1 <--------------------> mysql-node2
       SOURCE_HOST=mysql-node2           SOURCE_HOST=mysql-node1
```

### Escenario 2

```text
    Servidor A (192.168.1.11)             Servidor B (192.168.1.12)
    └── mysql-node1:3306   <---------->   └── mysql-node2:3306

    NODE1_SOURCE_HOST=192.168.1.12
    NODE2_SOURCE_HOST=192.168.1.11
```

En este segundo escenario no se usan nombres de servicio Docker entre hosts. Se usan IPs fijas de la LAN o reservas DHCP permanentes.

## 2. Principios de diseno

1. `GTID_MODE=ON` y `ENFORCE_GTID_CONSISTENCY=ON`.
2. `binlog_format=ROW` para replicacion mas segura.
3. `sync_binlog=1` e `innodb_flush_log_at_trx_commit=1` para durabilidad.
4. `skip_name_resolve=ON` para evitar resoluciones DNS dentro de MySQL.
5. `auto_increment_increment=2` y offsets distintos para evitar colision de llaves autoincrementales.
6. Scripts de bootstrap idempotentes que crean el usuario de replicacion e inician la replica automaticamente.

## 3. Estructura

```text
.
├── .env
├── .env.example
├── docker-compose.yml
├── docker-compose.node1.yml
├── docker-compose.node2.yml
├── mysql/
│   ├── init/
│   │   ├── common/
│   │   ├── node1/
│   │   ├── node2/
│   │   └── run-with-replication.sh
│   ├── node1/my.cnf
│   └── node2/my.cnf
└── README.md
```

## 4. Variables de entorno

Archivo base: `.env`

```dotenv
MYSQL_ROOT_PASSWORD=ChangeMeRootStrongPass!
MYSQL_DATABASE=appdb
REPL_USER=repl_user
REPL_PASSWORD=ChangeMeReplStrongPass!
MYSQL_PORT=3306
MYSQL_CONNECT_RETRIES=90
MYSQL_CONNECT_DELAY=2
NODE1_PORT=3307
NODE2_PORT=3308
NODE1_SOURCE_HOST=mysql-node2
NODE2_SOURCE_HOST=mysql-node1
```

Notas:

1. En escenario 1, `NODE1_SOURCE_HOST` y `NODE2_SOURCE_HOST` deben ser los nombres de servicio Docker: `mysql-node2` y `mysql-node1`.
2. En escenario 2, cambialos por las IPs del peer en la LAN.
3. `NODE1_PORT` y `NODE2_PORT` solo se usan en el compose del escenario 1.

## 5. Configuracion MySQL

### Nodo 1

Archivo: `mysql/node1/my.cnf`

```cnf
[mysqld]
bind-address=0.0.0.0
port=3306
server-id=1
log_bin=mysql-bin
binlog_format=ROW
sync_binlog=1
innodb_flush_log_at_trx_commit=1
log_replica_updates=ON
relay_log=relay-bin
relay_log_recovery=ON
skip_name_resolve=ON
gtid_mode=ON
enforce_gtid_consistency=ON
binlog_expire_logs_seconds=604800
auto_increment_increment=2
auto_increment_offset=1
read_only=OFF
super_read_only=OFF
default_authentication_plugin=mysql_native_password
explicit_defaults_for_timestamp=ON
skip-host-cache
skip-symbolic-links
```

### Nodo 2

Archivo: `mysql/node2/my.cnf`

La unica diferencia material es:

```cnf
server-id=2
auto_increment_offset=2
```

### Por que estos valores evitan colisiones

Con:

```text
auto_increment_increment=2
node1 offset=1
node2 offset=2
```

las claves quedan asi:

1. Nodo 1 genera: `1, 3, 5, 7...`
2. Nodo 2 genera: `2, 4, 6, 8...`

Esto evita que dos nodos autogeneren el mismo entero para una PK autoincremental.

## 6. Scripts de automatizacion

Los scripts hacen lo siguiente en cada arranque del contenedor:

1. Esperan a que el MySQL local este disponible.
2. Crean o ajustan el usuario de replicacion.
3. Esperan a que el peer este disponible por red.
4. Ejecutan `CHANGE REPLICATION SOURCE TO` con `SOURCE_AUTO_POSITION=1`.
5. Ejecutan `START REPLICA`.

Esto reemplaza la necesidad de entrar manualmente a la CLI para hacer bootstrap inicial.

## 7. Escenario 1: ejecutar ambos nodos en el mismo host

### Paso 1: revisar el `.env`

Confirma que estas variables queden asi:

```dotenv
NODE1_SOURCE_HOST=mysql-node2
NODE2_SOURCE_HOST=mysql-node1
NODE1_PORT=3307
NODE2_PORT=3308
```

### Paso 2: levantar el stack

```bash
docker compose up -d
```

### Paso 3: verificar que ambos contenedores esten sanos

```bash
docker compose ps
```

### Paso 4: revisar el estado de replicacion

En nodo 1:

```bash
docker exec -it mysql-node1 mysql -uroot -p"${MYSQL_ROOT_PASSWORD}" -e "SHOW REPLICA STATUS\\G"
```

En nodo 2:

```bash
docker exec -it mysql-node2 mysql -uroot -p"${MYSQL_ROOT_PASSWORD}" -e "SHOW REPLICA STATUS\\G"
```

Campos esperados:

1. `Replica_IO_Running: Yes`
2. `Replica_SQL_Running: Yes`
3. `Last_IO_Error:` vacio
4. `Last_SQL_Error:` vacio
5. `Source_Host:` apuntando al otro nodo
6. `Auto_Position: 1`

### Paso 5: prueba funcional bidireccional

Crear tabla desde nodo 1:

```bash
docker exec -it mysql-node1 mysql -uroot -p"${MYSQL_ROOT_PASSWORD}" -D appdb -e "CREATE TABLE IF NOT EXISTS test_mm (id BIGINT AUTO_INCREMENT PRIMARY KEY, origin VARCHAR(32) NOT NULL, created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP);"
```

Insertar en nodo 1:

```bash
docker exec -it mysql-node1 mysql -uroot -p"${MYSQL_ROOT_PASSWORD}" -D appdb -e "INSERT INTO test_mm(origin) VALUES ('node1');"
```

Insertar en nodo 2:

```bash
docker exec -it mysql-node2 mysql -uroot -p"${MYSQL_ROOT_PASSWORD}" -D appdb -e "INSERT INTO test_mm(origin) VALUES ('node2');"
```

Consultar desde cualquiera de los dos:

```bash
docker exec -it mysql-node1 mysql -uroot -p"${MYSQL_ROOT_PASSWORD}" -D appdb -e "SELECT * FROM test_mm ORDER BY id;"
```

Debes ver dos filas y los IDs alternados entre ambos nodos.

## 8. Escenario 2: dos servidores fisicos dentro de la misma LAN

Objetivo:

1. Servidor A ejecuta `docker-compose.node1.yml`.
2. Servidor B ejecuta `docker-compose.node2.yml`.
3. Cada uno publica `3306:3306` localmente.
4. La replicacion usa IP fija del peer.

### Servidor A

`.env`

```dotenv
MYSQL_ROOT_PASSWORD=ChangeMeRootStrongPass!
MYSQL_DATABASE=appdb
REPL_USER=repl_user
REPL_PASSWORD=ChangeMeReplStrongPass!
MYSQL_PORT=3306
MYSQL_CONNECT_RETRIES=90
MYSQL_CONNECT_DELAY=2
NODE1_SOURCE_HOST=192.168.1.12
NODE2_SOURCE_HOST=192.168.1.11
```

Arranque:

```bash
docker compose -f docker-compose.node1.yml up -d
```

### Servidor B

Usa el mismo `.env`, pero asegurate de que las IPs apunten al peer correcto.

Arranque:

```bash
docker compose -f docker-compose.node2.yml up -d
```

### Requisitos de red para escenario 2

1. Abrir `3306/tcp` entre ambos servidores a nivel firewall.
2. Verificar que ambos servidores puedan hacer TCP a la IP del peer.
3. Usar IP estatica o reserva DHCP fija para evitar cambios de direccion.
4. No usar nombres de servicio Docker para el peer entre maquinas distintas.

### Validaciones utiles

Desde servidor A:

```bash
nc -zv 192.168.1.12 3306
```

Desde servidor B:

```bash
nc -zv 192.168.1.11 3306
```

## 9. Monitoreo y troubleshooting

### Estado de la replica

```bash
docker exec -it mysql-node1 mysql -uroot -p"${MYSQL_ROOT_PASSWORD}" -e "SHOW REPLICA STATUS\\G"
docker exec -it mysql-node2 mysql -uroot -p"${MYSQL_ROOT_PASSWORD}" -e "SHOW REPLICA STATUS\\G"
```

### Estado binlog y GTID

```bash
docker exec -it mysql-node1 mysql -uroot -p"${MYSQL_ROOT_PASSWORD}" -e "SHOW BINARY LOG STATUS;"
docker exec -it mysql-node1 mysql -uroot -p"${MYSQL_ROOT_PASSWORD}" -e "SHOW VARIABLES LIKE 'gtid_mode';"
```

### Logs del contenedor

```bash
docker logs mysql-node1
docker logs mysql-node2
```

### Errores tipicos

1. `Replica_IO_Running: No`
   Revisa conectividad de red, firewall, IP del peer y credenciales de `REPL_USER`.
2. `Replica_SQL_Running: No`
   Revisa conflicto de datos, DDL incompatible o escrituras concurrentes sobre la misma fila.
3. `Access denied for user repl_user`
   Verifica password y que el usuario exista como `repl_user`@`%`.

## 10. Consideraciones de consistencia y split-brain

MySQL Maestro-Maestro no resuelve por si mismo conflictos logicos de negocio.

Recomendacion operativa:

1. Evita que ambos nodos actualicen el mismo registro al mismo tiempo.
2. Si tu aplicacion necesita multi-writer, particiona la escritura por dominio funcional, tenant o rango de claves.
3. Si no tienes una estrategia clara de conflicto, usa un nodo primario de escritura y el segundo como writer de contingencia, aunque ambos esten tecnicamente preparados para escribir.
4. Nunca asumas que Maestro-Maestro equivale a consenso distribuido o a base de datos multi-master con resolucion automatica de conflictos.

## 11. Despliegue manual sin Docker

Esta seccion explica el mismo montaje pero instalado directamente en dos servidores Linux.

### Suposiciones

1. Servidor A: `192.168.1.11`
2. Servidor B: `192.168.1.12`
3. MySQL 8.0 instalado en ambos.
4. Servicio `mysqld` habilitado.

### Paso 1: instalar MySQL 8.0

En distribuciones basadas en Debian o Ubuntu, el camino tipico es:

```bash
sudo apt update
sudo apt install mysql-server -y
```

Si tu distro no entrega MySQL 8.0 sino MariaDB, usa el repositorio oficial de MySQL.

### Paso 2: configurar `my.cnf` en servidor A

Archivo tipico: `/etc/mysql/mysql.conf.d/mysqld.cnf`

```cnf
[mysqld]
bind-address=0.0.0.0
server-id=1
log_bin=mysql-bin
binlog_format=ROW
sync_binlog=1
innodb_flush_log_at_trx_commit=1
log_replica_updates=ON
relay_log=relay-bin
relay_log_recovery=ON
skip_name_resolve=ON
gtid_mode=ON
enforce_gtid_consistency=ON
binlog_expire_logs_seconds=604800
auto_increment_increment=2
auto_increment_offset=1
read_only=OFF
super_read_only=OFF
```

### Paso 3: configurar `my.cnf` en servidor B

Mismo bloque, cambiando:

```cnf
server-id=2
auto_increment_offset=2
```

### Paso 4: reiniciar ambos servicios

```bash
sudo systemctl restart mysql
sudo systemctl status mysql
```

### Paso 5: crear usuario de replicacion en ambos servidores

En servidor A y B:

```sql
CREATE USER IF NOT EXISTS 'repl_user'@'%' IDENTIFIED WITH mysql_native_password BY 'ChangeMeReplStrongPass!';
ALTER USER 'repl_user'@'%' IDENTIFIED WITH mysql_native_password BY 'ChangeMeReplStrongPass!';
GRANT REPLICATION SLAVE, REPLICATION CLIENT ON *.* TO 'repl_user'@'%';
FLUSH PRIVILEGES;
```

### Paso 6: configurar replica en servidor A apuntando a B

```sql
STOP REPLICA;
RESET REPLICA ALL;
CHANGE REPLICATION SOURCE TO
  SOURCE_HOST='192.168.1.12',
  SOURCE_PORT=3306,
  SOURCE_USER='repl_user',
  SOURCE_PASSWORD='ChangeMeReplStrongPass!',
  SOURCE_AUTO_POSITION=1,
  GET_SOURCE_PUBLIC_KEY=1,
  SOURCE_CONNECT_RETRY=10;
START REPLICA;
```

### Paso 7: configurar replica en servidor B apuntando a A

```sql
STOP REPLICA;
RESET REPLICA ALL;
CHANGE REPLICATION SOURCE TO
  SOURCE_HOST='192.168.1.11',
  SOURCE_PORT=3306,
  SOURCE_USER='repl_user',
  SOURCE_PASSWORD='ChangeMeReplStrongPass!',
  SOURCE_AUTO_POSITION=1,
  GET_SOURCE_PUBLIC_KEY=1,
  SOURCE_CONNECT_RETRY=10;
START REPLICA;
```

### Paso 8: validar manualmente

```sql
SHOW REPLICA STATUS\G
SHOW BINARY LOG STATUS;
SHOW VARIABLES LIKE 'server_id';
SHOW VARIABLES LIKE 'gtid_mode';
```

### Paso 9: firewall y seguridad en servidores fisicos

1. Permite `3306/tcp` solo entre las IPs de ambos nodos.
2. No expongas `3306` a Internet.
3. Usa contrasenas fuertes para `root` y `repl_user`.
4. Si el entorno lo requiere, agrega TLS de replicacion y restringe reglas por firewall.

## 12. Reinicio limpio

Para borrar el laboratorio del escenario 1 y rehacer la inicializacion desde cero:

```bash
docker compose down -v
docker volume prune -f
docker compose up -d
```

Si no quieres borrar todos los volumenes Docker del host, elimina solo los del proyecto:

```bash
docker compose down -v
```

## 13. Resumen operativo

1. Escenario 1: usa `docker-compose.yml` y nombres de servicio Docker.
2. Escenario 2: usa `docker-compose.node1.yml` y `docker-compose.node2.yml`, con IPs LAN fijas.
3. La replicacion se auto-configura en el arranque usando GTID.
4. La proteccion contra colisiones autoincrementales ya viene incorporada.
5. La aplicacion sigue necesitando disciplina de escritura para evitar conflictos logicos.
