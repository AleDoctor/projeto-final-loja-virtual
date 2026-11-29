# Projeto Final – Versionando a estrutura do banco

**Autor:** Alex Farias

Estrutura do banco de dados **loja_virtual** (tabelas, views, procedures, função e trigger) em arquivos `.sql`, versionados com Git.

- **SGBD:** MySQL 8.0+ (os `CHECK` exigem 8.0.16 ou superior)
- **Banco:** `loja_virtual`

## Estrutura do repositório

| Arquivo | Conteúdo |
|---|---|
| `schema/00_database.sql` | Criação do banco |
| `schema/01_tables.sql` | Tabelas: categorias, clientes, produtos, pedidos, itens_pedido, log_status_pedido |
| `schema/02_views.sql` | Views: vw_pedidos_detalhados, vw_estoque_baixo, vw_vendas_por_categoria |
| `schema/03_procedures.sql` | Procedures: sp_adicionar_item, sp_atualizar_status, sp_relatorio_vendas |
| `schema/04_dados_exemplo.sql` | Dados de exemplo (opcional) |
| `schema/05_functions.sql` | Função: fn_total_pedido |
| `schema/06_triggers.sql` | Trigger: trg_pedidos_log_status |
| `schema/07_indices_e_alteracoes.sql` | `ALTER TABLE`: índices de desempenho e constraint extra (executar depois do schema completo) |
| `schema/08_seguranca_roles.sql` | Perfis (roles) e permissões de acesso (executar depois do schema completo) |
| `schema/schema_completo.sql` | Banco + tabelas + views + procedures + função + trigger em um único arquivo |
| `docs/modelo_conceitual.md` | Modelo conceitual (MER): entidades, relacionamentos, cardinalidades e visão geral das etapas |
| `docs/modelo_logico.md` | Modelo lógico: tabelas, chaves e normalização (1FN, 2FN, 3FN) |
| `docs/modelo_fisico.md` | Modelo físico: CREATE/ALTER TABLE, constraints e índices |
| `docs/infraestrutura_operacoes.md` | Documentação do DBA: arquitetura, backup e DR, capacidade, segurança/LGPD e SLA |
| `docs/regras_de_negocio.md` | Regras de negócio do banco |
| `docs/objetos_programaveis.md` | Documentação de procedures, views, função e trigger |
| `exportar_estrutura.sh` | Reexporta a estrutura a partir de um MySQL em execução |

## Documentação

- [Modelo conceitual (MER) e visão geral das etapas](docs/modelo_conceitual.md)
- [Modelo lógico e normalização](docs/modelo_logico.md)
- [Modelo físico](docs/modelo_fisico.md)
- [Infraestrutura e operações (DBA)](docs/infraestrutura_operacoes.md)
- [Regras de negócio](docs/regras_de_negocio.md)
- [Objetos programáveis](docs/objetos_programaveis.md)

## Como recriar o banco

```bash
mysql -u usuario -p < schema/schema_completo.sql
mysql -u usuario -p < schema/07_indices_e_alteracoes.sql
mysql -u usuario -p < schema/08_seguranca_roles.sql   # perfis de acesso
# opcional: dados de exemplo
mysql -u usuario -p < schema/04_dados_exemplo.sql
```

## Testando

```sql
USE loja_virtual;
SELECT * FROM vw_pedidos_detalhados;
SELECT * FROM vw_estoque_baixo;
SELECT id_pedido, fn_total_pedido(id_pedido) AS total FROM pedidos;
CALL sp_relatorio_vendas('2020-01-01', '2030-12-31');
CALL sp_atualizar_status(2, 'PAGO');
SELECT * FROM log_status_pedido;
```

## Como atualizar a estrutura após mudanças no banco

```bash
./exportar_estrutura.sh loja_virtual usuario
git add schema && git commit -m "chore: atualiza estrutura" && git push
```
