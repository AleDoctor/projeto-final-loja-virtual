# Dicionário de Dados – loja_virtual

**Autor:** Alex Farias

Este documento complementa a documentação do banco `loja_virtual` com o **Catálogo de Atributos** e o **Glossário de Termos de Negócio**, conforme a etapa final do projeto.

---

# 1. Catálogo de Atributos

## 1.1 Tabela `categorias`

| Nome lógico | Nome físico | Tipo de dado | NOT NULL | UNIQUE | DEFAULT | Descrição |
|---|---|---|---|---|---|---|
| Identificador da categoria | `id_categoria` | `INT UNSIGNED` | Sim | Sim (PK) | AUTO_INCREMENT | Identifica unicamente uma categoria. |
| Nome da categoria | `nome` | `VARCHAR(80)` | Sim | Sim | — | Nome utilizado para identificar a categoria dos produtos. |

## 1.2 Tabela `clientes`

| Nome lógico | Nome físico | Tipo de dado | NOT NULL | UNIQUE | DEFAULT | Descrição |
|---|---|---|---|---|---|---|
| Identificador do cliente | `id_cliente` | `INT UNSIGNED` | Sim | Sim (PK) | AUTO_INCREMENT | Identifica unicamente um cliente. |
| Nome do cliente | `nome` | `VARCHAR(120)` | Sim | Não | — | Nome do cliente cadastrado. |
| E-mail do cliente | `email` | `VARCHAR(120)` | Sim | Sim | — | Endereço de e-mail do cliente; deve ser único e atender ao formato básico definido pela regra de negócio. |
| Telefone do cliente | `telefone` | `VARCHAR(20)` | Não | Não | `NULL` | Telefone informado para contato com o cliente. |
| Data de cadastro | `criado_em` | `DATETIME` | Sim | Não | `CURRENT_TIMESTAMP` | Data e hora em que o cadastro do cliente é criado. |

## 1.3 Tabela `produtos`

| Nome lógico | Nome físico | Tipo de dado | NOT NULL | UNIQUE | DEFAULT | Descrição |
|---|---|---|---|---|---|---|
| Identificador do produto | `id_produto` | `INT UNSIGNED` | Sim | Sim (PK) | AUTO_INCREMENT | Identifica unicamente um produto. |
| Identificador da categoria | `id_categoria` | `INT UNSIGNED` | Sim | Não | — | Referência à categoria à qual o produto pertence. |
| Nome do produto | `nome` | `VARCHAR(120)` | Sim | Não | — | Nome utilizado para identificar o produto. |
| Preço do produto | `preco` | `DECIMAL(10,2)` | Sim | Não | — | Valor monetário atual do produto; não pode ser negativo. |
| Quantidade em estoque | `estoque` | `INT` | Sim | Não | `0` | Quantidade disponível do produto; não pode ser negativa. |
| Produto ativo | `ativo` | `TINYINT(1)` | Sim | Não | `1` | Indica se o produto está ativo para venda. `1` representa ativo e `0` representa desativado. |

## 1.4 Tabela `pedidos`

| Nome lógico | Nome físico | Tipo de dado | NOT NULL | UNIQUE | DEFAULT | Descrição |
|---|---|---|---|---|---|---|
| Identificador do pedido | `id_pedido` | `INT UNSIGNED` | Sim | Sim (PK) | AUTO_INCREMENT | Identifica unicamente um pedido. |
| Identificador do cliente | `id_cliente` | `INT UNSIGNED` | Sim | Não | — | Referência ao cliente responsável pelo pedido. |
| Data do pedido | `data_pedido` | `DATETIME` | Sim | Não | `CURRENT_TIMESTAMP` | Data e hora de criação do pedido. |
| Status do pedido | `status` | `ENUM('ABERTO','PAGO','ENVIADO','CANCELADO')` | Sim | Não | `ABERTO` | Situação atual do pedido. |

## 1.5 Tabela `itens_pedido`

| Nome lógico | Nome físico | Tipo de dado | NOT NULL | UNIQUE | DEFAULT | Descrição |
|---|---|---|---|---|---|---|
| Identificador do item | `id_item` | `INT UNSIGNED` | Sim | Sim (PK) | AUTO_INCREMENT | Identifica unicamente um item de pedido. |
| Identificador do pedido | `id_pedido` | `INT UNSIGNED` | Sim | Não | — | Referência ao pedido ao qual o item pertence. |
| Identificador do produto | `id_produto` | `INT UNSIGNED` | Sim | Não | — | Referência ao produto vendido no item. |
| Quantidade do produto | `quantidade` | `INT` | Sim | Não | — | Quantidade do produto no item; deve ser maior que zero. |
| Preço unitário da venda | `preco_unitario` | `DECIMAL(10,2)` | Sim | Não | — | Preço do produto registrado no momento em que foi adicionado ao pedido. |

**Observação sobre unicidade:** `id_pedido` e `id_produto` formam uma restrição `UNIQUE` composta. Assim, o mesmo produto não aparece mais de uma vez no mesmo pedido.

## 1.6 Tabela `log_status_pedido`

| Nome lógico | Nome físico | Tipo de dado | NOT NULL | UNIQUE | DEFAULT | Descrição |
|---|---|---|---|---|---|---|
| Identificador do log | `id_log` | `BIGINT UNSIGNED` | Sim | Sim (PK) | AUTO_INCREMENT | Identifica unicamente um registro do histórico. |
| Identificador do pedido | `id_pedido` | `INT UNSIGNED` | Sim | Não | — | Identifica o pedido cuja alteração de status foi registrada. |
| Status anterior | `status_anterior` | `VARCHAR(20)` | Sim | Não | — | Status do pedido antes da alteração. |
| Novo status | `status_novo` | `VARCHAR(20)` | Sim | Não | — | Status do pedido depois da alteração. |
| Data da alteração | `alterado_em` | `DATETIME` | Sim | Não | `CURRENT_TIMESTAMP` | Data e hora em que a mudança de status foi registrada. |

**Observação:** `log_status_pedido.id_pedido` não possui chave estrangeira de propósito. O histórico deve permanecer mesmo que o pedido seja excluído.

---

# 2. Restrições e relacionamentos relevantes

| Tabela | Atributo(s) | Restrição | Finalidade |
|---|---|---|---|
| `categorias` | `id_categoria` | PRIMARY KEY | Identificar a categoria. |
| `categorias` | `nome` | UNIQUE | Impedir categorias com o mesmo nome. |
| `clientes` | `id_cliente` | PRIMARY KEY | Identificar o cliente. |
| `clientes` | `email` | UNIQUE | Impedir e-mails duplicados. |
| `clientes` | `email` | CHECK `ck_clientes_email` | Validar o formato básico do e-mail. |
| `produtos` | `id_produto` | PRIMARY KEY | Identificar o produto. |
| `produtos` | `id_categoria` | FOREIGN KEY | Garantir que a categoria exista. |
| `produtos` | `preco` | CHECK `ck_produtos_preco` | Impedir preço negativo. |
| `produtos` | `estoque` | CHECK `ck_produtos_estoque` | Impedir estoque negativo. |
| `pedidos` | `id_pedido` | PRIMARY KEY | Identificar o pedido. |
| `pedidos` | `id_cliente` | FOREIGN KEY | Garantir que o cliente exista. |
| `itens_pedido` | `id_item` | PRIMARY KEY | Identificar o item. |
| `itens_pedido` | `id_pedido` | FOREIGN KEY + `ON DELETE CASCADE` | Relacionar o item ao pedido e remover seus itens quando o pedido for apagado. |
| `itens_pedido` | `id_produto` | FOREIGN KEY | Garantir que o produto exista. |
| `itens_pedido` | `id_pedido`, `id_produto` | UNIQUE composto | Impedir repetição do mesmo produto dentro do pedido. |
| `itens_pedido` | `quantidade` | CHECK `ck_itens_quantidade` | Exigir quantidade maior que zero. |
| `log_status_pedido` | `id_log` | PRIMARY KEY | Identificar o registro de histórico. |

---

# 3. Glossário de Termos de Negócio

| Termo | Definição |
|---|---|
| Categoria | Classificação utilizada para organizar os produtos da loja virtual. |
| Cliente | Pessoa cadastrada no sistema que pode realizar pedidos. |
| Produto | Item comercializado pela loja virtual, associado a uma categoria, preço e estoque. |
| Produto ativo | Produto marcado com `ativo = 1` e que pode ser vendido pela procedure de inclusão de itens. |
| Produto inativo | Produto marcado com `ativo = 0`; não pode ser vendido pela procedure `sp_adicionar_item`. |
| Estoque | Quantidade disponível de determinado produto para venda. |
| Estoque baixo | Situação em que um produto ativo possui 5 unidades ou menos em estoque. |
| Pedido | Registro de uma compra realizada por um cliente. |
| Pedido aberto | Pedido cujo status é `ABERTO` e que pode receber novos itens. |
| Pedido pago | Pedido cujo status é `PAGO`. |
| Pedido enviado | Pedido cujo status é `ENVIADO`. |
| Pedido cancelado | Pedido cujo status é `CANCELADO`; não pode ter seu status alterado novamente e, ao ser cancelado pela procedure, devolve seus itens ao estoque. |
| Item de pedido | Registro que representa um produto e sua quantidade dentro de um pedido. |
| Quantidade | Número de unidades de um produto presentes em um item de pedido. |
| Preço unitário | Valor do produto registrado no item no momento da venda. |
| Valor total do pedido | Soma de `quantidade × preco_unitario` dos itens do pedido. Um pedido sem itens possui total 0. |
| Faturamento | Soma dos valores dos itens vendidos, desconsiderando pedidos cancelados nas consultas e relatórios definidos pelo projeto. |
| Status do pedido | Situação atual do pedido, limitada a `ABERTO`, `PAGO`, `ENVIADO` ou `CANCELADO`. |
| Histórico de status | Registros das mudanças de status realizadas após a criação do trigger de auditoria. |
| Auditoria | Registro automático das mudanças de status de pedidos por meio do trigger `trg_pedidos_log_status`. |
| Estoque suficiente | Condição em que a quantidade disponível do produto é igual ou superior à quantidade solicitada. |
| Venda | Operação de inclusão de um produto em um pedido aberto, com redução correspondente do estoque. |
| Faturamento por categoria | Valor total das vendas agrupadas por categoria, sem considerar pedidos cancelados. |
| Relatório de vendas | Consulta que apresenta, por dia, a quantidade de pedidos e o faturamento em um período informado. |
| Transação | Unidade de operação usada nas procedures de alteração de itens/estoque e de status, permitindo `COMMIT` ou `ROLLBACK`. |

---

# 4. Convenções utilizadas

- **Nome lógico:** descrição compreensível para usuários de negócio e documentação.
- **Nome físico:** nome efetivamente utilizado no banco de dados.
- **NOT NULL:** indica que o atributo é obrigatório.
- **UNIQUE:** impede valores repetidos na coluna ou combinação indicada.
- **DEFAULT:** valor utilizado automaticamente quando nenhum valor é informado.
- **PRIMARY KEY (PK):** identifica de forma única cada registro.
- **FOREIGN KEY (FK):** estabelece referência entre tabelas.
- **CHECK:** impõe uma condição que deve ser satisfeita pelo valor armazenado.
