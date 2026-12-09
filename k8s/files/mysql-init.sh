#!/bin/bash
# Runs ONCE, on the first start of an empty data directory (mysql image entrypoint).
# Passwords come from files mounted from the Kubernetes Secret (synced from SSM).
# Allowed password characters: letters, digits and  ! # % * + - = _ ^ ~  (no quote, backslash, $ or backtick).
set -euo pipefail

S=/secrets
rd() { tr -d '\n' <"$S/$1"; }
export MYSQL_PWD
MYSQL_PWD="$(rd mysql_root_password)"

mysql -uroot <<SQL
-- Password policy enforced by the database itself (variant: min length 14, symbol required).
INSTALL COMPONENT 'file://component_validate_password';
SET PERSIST validate_password.length = 14;
SET PERSIST validate_password.policy = 'MEDIUM';
SET PERSIST validate_password.special_char_count = 1;
SET PERSIST validate_password.mixed_case_count = 1;
SET PERSIST validate_password.number_count = 1;

CREATE DATABASE IF NOT EXISTS campus;

CREATE USER 'admin'@'%'    IDENTIFIED BY '$(rd admin_password)';
CREATE USER 'app_rw'@'%'   IDENTIFIED BY '$(rd app_rw_password)' WITH MAX_USER_CONNECTIONS 50;
CREATE USER 'app_ro'@'%'   IDENTIFIED BY '$(rd app_ro_password)' WITH MAX_USER_CONNECTIONS 10;
CREATE USER 'exporter'@'%' IDENTIFIED BY '$(rd exporter_password)' WITH MAX_USER_CONNECTIONS 3;

-- admin: DDL and everything on the app database
GRANT ALL PRIVILEGES ON campus.* TO 'admin'@'%';
-- app_rw: DML only (CREATE/ALTER/INDEX because the app creates its tables on startup; no DROP)
GRANT SELECT, INSERT, UPDATE, DELETE, CREATE, ALTER, INDEX ON campus.* TO 'app_rw'@'%';
-- app_ro: SELECT only (reporting, Grafana)
GRANT SELECT ON campus.* TO 'app_ro'@'%';
-- exporter: metrics only
GRANT PROCESS, REPLICATION CLIENT ON *.* TO 'exporter'@'%';
GRANT SELECT ON performance_schema.* TO 'exporter'@'%';
FLUSH PRIVILEGES;
SQL
echo "roles and password policy created"
