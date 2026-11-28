#!/usr/bin/env bash
# Cria commits separados e envia ao GitHub
# Uso: ./publicar.sh https://github.com/SEU_USUARIO/NOME_DO_REPO.git
set -euo pipefail
REPO="${1:?Uso: ./publicar.sh URL_DO_REPOSITORIO}"

[ -d .git ] || git init
git branch -M main

git add README.md .gitignore exportar_estrutura.sh publicar.sh
git commit -m "docs: adiciona README e scripts de exportação" || true
git add schema/00_database.sql schema/01_tables.sql
git commit -m "feat: adiciona estrutura das tabelas" || true
git add schema/02_views.sql
git commit -m "feat: adiciona views" || true
git add schema/03_procedures.sql
git commit -m "feat: adiciona procedures e functions" || true
git add schema/04_dados_exemplo.sql schema/schema_completo.sql
git commit -m "feat: adiciona schema completo" || true

git remote remove origin 2>/dev/null || true
git remote add origin "$REPO"
git push -u origin main
echo "Enviado! Link para entregar: ${REPO%.git}"
