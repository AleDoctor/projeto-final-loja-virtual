# Objetos Programáveis – loja_virtual

**Autor:** Alex Farias

Documentação das views, stored procedures, função e trigger do banco `loja_virtual`. Os códigos-fonte estão em `schema/02_views.sql`, `schema/03_procedures.sql`, `schema/05_functions.sql` e `schema/06_triggers.sql`.

| Tipo | Quantidade | Objetos |
|---|---|---|
| Views | 3 | `vw_pedidos_detalhados`, `vw_estoque_baixo`, `vw_vendas_por_categoria` |
| Stored Procedures | 3 | `sp_adicionar_item`, `sp_atualizar_status`, `sp_relatorio_vendas` |
| Triggers | 1 | `trg_pedidos_log_status` |
| Funções | 1 | `fn_total_pedido` |

---

## Stored Procedures

### sp_adicionar_item

**Objetivo:** adicionar um produto a um pedido aberto, registrando o preço atual e reduzindo o estoque, tudo em uma única transação.

| Parâmetro | Direção | Tipo | Descrição |
|---|---|---|---|
| `p_id_pedido` | IN | `INT UNSIGNED` | Pedido que receberá o item |
| `p_id_produto` | IN | `INT UNSIGNED` | Produto a ser vendido |
| `p_quantidade` | IN | `INT` | Quantidade (deve ser maior que zero) |

**Saída:** nenhum resultado é retornado. O efeito é gravar o item em `itens_pedido` e reduzir `produtos.estoque`. Em caso de erro, gera uma exceção e desfaz tudo.

**Regras aplicadas:** RN11, RN15, RN16, RN17, RN18, RN19, RN24, RN25.

**Erros possíveis:** quantidade inválida, pedido não encontrado, pedido não ABERTO, produto não encontrado ou inativo, estoque insuficiente.

**Exemplo:**
```sql
CALL sp_adicionar_item(1, 2, 3);  -- 3 unidades do produto 2 no pedido 1
```

---

### sp_atualizar_status

**Objetivo:** alterar o status de um pedido. Se o novo status for `CANCELADO`, devolve ao estoque os produtos do pedido.

| Parâmetro | Direção | Tipo | Descrição |
|---|---|---|---|
| `p_id_pedido` | IN | `INT UNSIGNED` | Pedido a atualizar |
| `p_novo_status` | IN | `VARCHAR(20)` | `ABERTO`, `PAGO`, `ENVIADO` ou `CANCELADO` |

**Saída:** nenhum resultado é retornado. O efeito é atualizar `pedidos.status` e, no cancelamento, aumentar `produtos.estoque`.

**Regras aplicadas:** RN10, RN12, RN13, RN24.

**Erros possíveis:** status inválido, pedido não encontrado, pedido já cancelado.

**Exemplo:**
```sql
CALL sp_atualizar_status(1, 'PAGO');
CALL sp_atualizar_status(2, 'CANCELADO');  -- devolve os itens ao estoque
```

---

### sp_relatorio_vendas

**Objetivo:** listar o faturamento de cada dia dentro de um período, desconsiderando pedidos cancelados.

| Parâmetro | Direção | Tipo | Descrição |
|---|---|---|---|
| `p_inicio` | IN | `DATE` | Primeiro dia do período (inclusive) |
| `p_fim` | IN | `DATE` | Último dia do período (inclusive) |

**Saída:** um conjunto de resultados, ordenado por dia, com as colunas:

| Coluna | Descrição |
|---|---|
| `dia` | Data da venda |
| `pedidos` | Quantidade de pedidos do dia |
| `faturamento` | Soma de `quantidade × preco_unitario` no dia |

**Regras aplicadas:** RN23.

**Exemplo:**
```sql
CALL sp_relatorio_vendas('2026-12-01', '2026-12-31');
```

---

## Views

### vw_pedidos_detalhados

**Objetivo:** mostrar cada pedido com os dados do cliente e o valor total calculado.

**Parâmetros:** não possui (views não recebem parâmetros).

**Colunas de saída:** `id_pedido`, `data_pedido`, `status`, `id_cliente`, `cliente`, `email_cliente`, `valor_total`.

**Tabelas usadas:** `pedidos`, `clientes`, `itens_pedido`. **Regras:** RN20.

```sql
SELECT * FROM vw_pedidos_detalhados WHERE status = 'PAGO';
```

---

### vw_estoque_baixo

**Objetivo:** listar os produtos ativos com 5 unidades ou menos em estoque, para orientar a reposição.

**Parâmetros:** não possui.

**Colunas de saída:** `id_produto`, `produto`, `categoria`, `estoque`.

**Tabelas usadas:** `produtos`, `categorias`. **Regras:** RN21.

```sql
SELECT * FROM vw_estoque_baixo;
```

---

### vw_vendas_por_categoria

**Objetivo:** mostrar o total de unidades vendidas e o faturamento de cada categoria, sem contar pedidos cancelados.

**Parâmetros:** não possui.

**Colunas de saída:** `id_categoria`, `categoria`, `unidades_vendidas`, `faturamento`.

**Tabelas usadas:** `itens_pedido`, `pedidos`, `produtos`, `categorias`. **Regras:** RN22.

```sql
SELECT * FROM vw_vendas_por_categoria ORDER BY faturamento DESC;
```

---

## Função

### fn_total_pedido

**Objetivo:** calcular o valor total de um pedido (soma de `quantidade × preco_unitario` dos itens). Pode ser usada dentro de qualquer consulta.

| Parâmetro | Direção | Tipo | Descrição |
|---|---|---|---|
| `p_id_pedido` | IN | `INT UNSIGNED` | Pedido a ser calculado |

**Retorno:** `DECIMAL(10,2)`, com o valor total. Retorna `0` se o pedido não tiver itens ou não existir.

**Características:** `READS SQL DATA` (apenas lê dados, não altera nada). **Regras aplicadas:** RN20, RN26.

```sql
SELECT fn_total_pedido(1);
SELECT id_pedido, status, fn_total_pedido(id_pedido) AS total FROM pedidos;
```

---

## Trigger

### trg_pedidos_log_status

**Objetivo:** registrar automaticamente, na tabela `log_status_pedido`, toda mudança de status de um pedido, criando um histórico de auditoria.

| Característica | Valor |
|---|---|
| Tabela monitorada | `pedidos` |
| Momento / evento | `AFTER UPDATE` (depois de cada atualização), para cada linha afetada |
| Condição | só grava quando o status **realmente mudou** (`OLD.status <=> NEW.status` é falso) |
| Parâmetros de entrada | não possui (usa os valores `OLD` e `NEW` da linha alterada) |
| Saída | uma nova linha em `log_status_pedido` |

**Colunas gravadas em `log_status_pedido`:** `id_pedido`, `status_anterior`, `status_novo` e `alterado_em` (preenchida automaticamente com a data/hora). **Regras aplicadas:** RN27, RN28.

O trigger dispara tanto quando o status é alterado pela procedure `sp_atualizar_status` quanto por um `UPDATE` direto na tabela.

```sql
CALL sp_atualizar_status(2, 'PAGO');
SELECT * FROM log_status_pedido;   -- mostra ABERTO -> PAGO para o pedido 2
```

---

## Como testar tudo

```sql
USE loja_virtual;
SOURCE schema/04_dados_exemplo.sql;   -- carrega os dados de exemplo
SELECT * FROM vw_pedidos_detalhados;
SELECT * FROM vw_estoque_baixo;
SELECT * FROM vw_vendas_por_categoria;
CALL sp_relatorio_vendas('2020-01-01', '2030-12-31');
SELECT id_pedido, fn_total_pedido(id_pedido) AS total FROM pedidos;
CALL sp_atualizar_status(2, 'PAGO');
SELECT * FROM log_status_pedido;
```
