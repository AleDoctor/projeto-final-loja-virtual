**Autor:** Alex Farias

# Projeto Final – Versionando a estrutura do banco

Estrutura do banco de dados **loja_virtual** (tabelas, views e procedures) em arquivos `.sql`, versionados com Git.

- **SGBD:** MySQL 8.0+ (os `CHECK` exigem 8.0.16 ou superior)
- **Banco:** `loja_virtual`

## Estrutura do repositório

| Arquivo | Conteúdo |
|---|---|
| `schema/00_database.sql` | Criação do banco |
| `schema/01_tables.sql` | Tabelas: categorias, clientes, produtos, pedidos, itens_pedido |
| `schema/02_views.sql` | Views: vw_pedidos_detalhados, vw_estoque_baixo, vw_vendas_por_categoria |
| `schema/03_procedures.sql` | Procedures: sp_adicionar_item, sp_atualizar_status, sp_relatorio_vendas |
| `schema/04_dados_exemplo.sql` | Dados de exemplo (opcional) |
| `schema/schema_completo.sql` | Banco + tabelas + views + procedures em um único arquivo |
| `exportar_estrutura.sh` | Reexporta a estrutura a partir de um MySQL em execução |

## Como recriar o banco

```bash
mysql -u usuario -p < schema/schema_completo.sql
# opcional: dados de exemplo
mysql -u usuario -p < schema/04_dados_exemplo.sql
```

## Testando

```sql
USE loja_virtual;
SELECT * FROM vw_pedidos_detalhados;
SELECT * FROM vw_estoque_baixo;
CALL sp_relatorio_vendas('2020-01-01', '2030-12-31');
```

## Como atualizar a estrutura após mudanças no banco

```bash
./exportar_estrutura.sh loja_virtual usuario
git add schema && git commit -m "chore: atualiza estrutura" && git push
```
