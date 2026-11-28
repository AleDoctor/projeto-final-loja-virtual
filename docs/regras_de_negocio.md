# Regras de Negócio – loja_virtual

**Autor:** Alex Farias

Este documento descreve as regras de negócio implementadas no banco de dados `loja_virtual`. Cada regra indica **onde** ela é garantida (restrição da tabela, view ou procedure).

## 1. Cadastros

| # | Regra | Onde é garantida |
|---|---|---|
| RN01 | O nome de uma categoria é único. | `categorias`: `UNIQUE (nome)` |
| RN02 | O e-mail de um cliente é único e obrigatório; não pode haver dois clientes com o mesmo e-mail. | `clientes`: `UNIQUE (email)`, `NOT NULL` |
| RN03 | A data de cadastro do cliente é preenchida automaticamente. | `clientes.criado_em` (`DEFAULT CURRENT_TIMESTAMP`) |
| RN04 | Todo produto pertence a uma categoria existente. | `produtos`: chave estrangeira para `categorias` |
| RN05 | O preço de um produto não pode ser negativo. | `produtos`: `CHECK (preco >= 0)` |
| RN06 | O estoque de um produto não pode ficar negativo. | `produtos`: `CHECK (estoque >= 0)` |
| RN07 | Um produto pode ser desativado (`ativo = 0`) sem ser apagado, e produtos inativos não podem ser vendidos. | `produtos.ativo` e `sp_adicionar_item` |
| RN29 | O e-mail do cliente deve ter formato básico `algo@dominio.ext`. | `clientes`: `CHECK ck_clientes_email` (script `07_indices_e_alteracoes.sql`) |

## 2. Pedidos

| # | Regra | Onde é garantida |
|---|---|---|
| RN08 | Todo pedido pertence a um cliente existente. | `pedidos`: chave estrangeira para `clientes` |
| RN09 | Todo pedido nasce com status **ABERTO** e com a data/hora atual. | `pedidos`: valores padrão |
| RN10 | O status de um pedido só pode ser `ABERTO`, `PAGO`, `ENVIADO` ou `CANCELADO`. | `pedidos.status` (`ENUM`) e `sp_atualizar_status` |
| RN11 | Itens só podem ser adicionados a pedidos com status **ABERTO**. | `sp_adicionar_item` |
| RN12 | Um pedido **cancelado** não pode mais ter o status alterado. | `sp_atualizar_status` |
| RN13 | Ao **cancelar** um pedido, as quantidades dos seus itens voltam ao estoque. | `sp_atualizar_status` |
| RN14 | Ao apagar um pedido, os seus itens são apagados junto. | `itens_pedido`: `ON DELETE CASCADE` |

## 3. Itens do pedido

| # | Regra | Onde é garantida |
|---|---|---|
| RN15 | A quantidade de um item deve ser maior que zero. | `itens_pedido`: `CHECK`; `sp_adicionar_item` |
| RN16 | Um mesmo produto aparece **uma única vez** por pedido. Ao adicioná-lo de novo, a quantidade é somada ao item existente. | `itens_pedido`: `UNIQUE (id_pedido, id_produto)`; `ON DUPLICATE KEY UPDATE` |
| RN17 | A venda só é feita se houver **estoque suficiente**; caso contrário a operação é recusada. | `sp_adicionar_item` |
| RN18 | Ao adicionar um item, o estoque do produto é **reduzido** na quantidade vendida. | `sp_adicionar_item` |
| RN19 | O **preço do produto é copiado** para o item no momento da venda (`preco_unitario`). Mudanças futuras no preço do produto não alteram pedidos já feitos. | `sp_adicionar_item` |

## 4. Cálculos e consultas

| # | Regra | Onde é garantida |
|---|---|---|
| RN20 | O **valor total** de um pedido é a soma de `quantidade × preco_unitario` de todos os seus itens. Pedido sem itens tem total 0. | `vw_pedidos_detalhados` |
| RN21 | Um produto ativo está com **estoque baixo** quando tem 5 unidades ou menos. | `vw_estoque_baixo` |
| RN22 | O faturamento por categoria **ignora pedidos cancelados**. | `vw_vendas_por_categoria` |
| RN23 | O relatório de vendas por período **ignora pedidos cancelados**, agrupa por dia, inclui as duas datas informadas e mostra apenas os dias em que houve venda. | `sp_relatorio_vendas` |

## 5. Atomicidade e consistência

- **RN24:** `sp_adicionar_item` e `sp_atualizar_status` rodam dentro de uma **transação**. Se qualquer validação ou comando falhar, tudo é desfeito (`ROLLBACK`), e o banco não fica com um pedido pela metade ou com o estoque inconsistente.
- **RN25:** as linhas do pedido e do produto são **bloqueadas** (`FOR UPDATE`) durante a operação, para evitar que duas vendas simultâneas vendam o mesmo último item.

## 6. Funções e auditoria

| # | Regra | Onde é garantida |
|---|---|---|
| RN26 | O valor total de um pedido pode ser obtido por uma função reutilizável, com o mesmo cálculo da RN20. | `fn_total_pedido` |
| RN27 | **Toda mudança de status** de um pedido é registrada automaticamente com o status anterior, o novo status e a data/hora. | trigger `trg_pedidos_log_status` |
| RN28 | O histórico de status **não depende da existência do pedido**: não há chave estrangeira, então o registro permanece mesmo que o pedido seja apagado. Atualizações que não mudam o status não geram registro. | `log_status_pedido` e trigger |

## 7. Mensagens de erro

As validações das procedures interrompem a operação com uma mensagem clara (`SQLSTATE '45000'`):

| Mensagem | Quando ocorre |
|---|---|
| `Quantidade deve ser maior que zero` | `p_quantidade <= 0` |
| `Pedido não encontrado` | `id_pedido` inexistente |
| `Só é possível alterar pedidos ABERTOS` | adicionar item em pedido que não está ABERTO |
| `Produto não encontrado ou inativo` | produto inexistente ou com `ativo = 0` |
| `Estoque insuficiente` | quantidade maior que o estoque |
| `Status inválido` | status fora dos 4 permitidos |
| `Pedido cancelado não pode ser alterado` | tentar mudar o status de um pedido cancelado |

## 8. Limitações conhecidas

- As **transições de status** não seguem uma ordem obrigatória: por exemplo, a procedure permite voltar de `PAGO` para `ABERTO`. Uma melhoria possível é validar a sequência `ABERTO → PAGO → ENVIADO`.
- Ao adicionar um produto que **já está no pedido**, a quantidade é somada, mas o `preco_unitario` continua sendo o preço da primeira vez.
- O histórico de status só registra mudanças feitas **depois** da criação do trigger; pedidos alterados antes disso não aparecem no log.
- O banco **não calcula impostos, frete ou descontos**; o valor total é a soma simples dos itens.
