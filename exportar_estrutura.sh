#!/usr/bin/env bash
# Exporta tabelas, views e procedures do MySQL para arquivos .sql
# Uso: ./exportar_estrutura.sh nome_do_banco usuario [host]
set -euo pipefail

DB="${1:?Uso: ./exportar_estrutura.sh nome_do_banco usuario [host]}"
USUARIO="${2:?Uso: ./exportar_estrutura.sh nome_do_banco usuario [host]}"
HOST="${3:-localhost}"

read -rsp "Senha do MySQL para $USUARIO: " MYSQL_PWD; echo
export MYSQL_PWD

OPTS=(-h "$HOST" -u "$USUARIO")
DUMP=(mysqldump "${OPTS[@]}" --skip-dump-date --no-tablespaces)
mkdir -p schema

echo "==> Tabelas"
TABELAS=$(mysql "${OPTS[@]}" -N -B -e "SELECT TABLE_NAME FROM information_schema.TABLES WHERE TABLE_SCHEMA='$DB' AND TABLE_TYPE='BASE TABLE'")
# shellcheck disable=SC2086
"${DUMP[@]}" --no-data --skip-triggers "$DB" $TABELAS > schema/01_tables.sql

echo "==> Views"
: > schema/02_views.sql
VIEWS=$(mysql "${OPTS[@]}" -N -B -e "SELECT TABLE_NAME FROM information_schema.VIEWS WHERE TABLE_SCHEMA='$DB'")
for v in $VIEWS; do
  echo "DROP VIEW IF EXISTS \`$v\`;" >> schema/02_views.sql
  mysql "${OPTS[@]}" -N -B -r -e "SHOW CREATE VIEW \`$DB\`.\`$v\`" \
    | cut -f2 \
    | sed -E 's/DEFINER=`[^`]*`@`[^`]*` //' >> schema/02_views.sql
  echo ";" >> schema/02_views.sql
  echo "" >> schema/02_views.sql
done

echo "==> Procedures e functions"
"${DUMP[@]}" --routines --no-create-info --no-data --skip-triggers "$DB" > schema/03_procedures.sql

echo "==> Schema completo"
"${DUMP[@]}" --no-data --routines --triggers "$DB" > schema/schema_completo.sql

echo "Pronto! Arquivos gerados em ./schema:"
ls -l schema
