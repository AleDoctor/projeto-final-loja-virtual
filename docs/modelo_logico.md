# Modelo Lógico – loja_virtual

**Autor:** Alex Farias

Este documento apresenta o **modelo lógico** do banco `loja_virtual` (SGBD MySQL 8.0): tabelas, colunas, tipos de dados, chaves primárias (PK), chaves estrangeiras (FK), relacionamentos e o processo de normalização até a 3ª Forma Normal. A implementação física está em [`schema/01_tables.sql`](../schema/01_tables.sql).

## 1. Diagrama entidade-relacionamento

```mermaid
erDiagram
    CATEGORIAS ||--o{ PRODUTOS : classifica
    CLIENTES ||--o{ PEDIDOS : realiza
    PEDIDOS ||--o{ ITENS_PEDIDO : contem
    PRODUTOS ||--o{ ITENS_PEDIDO : "e vendido em"
    PEDIDOS ||--o{ LOG_STATUS_PEDIDO : "tem historico"

    CATEGORIAS {
        INT id_categoria PK
        VARCHAR nome UK
    }
    CLIENTES {
        INT id_cliente PK
        VARCHAR nome
        VARCHAR email UK
        VARCHAR telefone
        DATETIME criado_em
    }
    PRODUTOS {
        INT id_produto PK
        INT id_categoria FK
        VARCHAR nome
        DECIMAL preco
        INT estoque
        TINYINT ativo
    }
    PEDIDOS {
        INT id_pedido PK
        INT id_cliente FK
        DATETIME data_pedido
        ENUM status
    }
    ITENS_PEDIDO {
        INT id_item PK
        INT id_pedido FK
        INT id_produto FK
        INT quantidade
        DECIMAL preco_unitario
    }
    LOG_STATUS_PEDIDO {
        BIGINT id_log PK
        INT id_pedido
        VARCHAR status_anterior
        VARCHAR status_novo
        DATETIME alterado_em
    }
```

Legenda: `PK` chave primária, `FK` chave estrangeira, `UK` valor único. O símbolo `||--o{` indica relacionamento **1 para N**.

## 2. Relacionamentos

| Relação | Cardinalidade | Chave estrangeira | Observação |
|---|---|---|---|
| `categorias` → `produtos` | 1 : N | `produtos.id_categoria` | Um produto pertence a uma categoria; uma categoria tem vários produtos. |
| `clientes` → `pedidos` | 1 : N | `pedidos.id_cliente` | Um cliente faz vários pedidos. |
| `pedidos` → `itens_pedido` | 1 : N | `itens_pedido.id_pedido` | `ON DELETE CASCADE`: apagar o pedido apaga seus itens. |
| `produtos` → `itens_pedido` | 1 : N | `itens_pedido.id_produto` | Um produto aparece em vários itens. |
| `pedidos` ↔ `produtos` | N : N | (via `itens_pedido`) | A relação muitos-para-muitos é resolvida pela tabela associativa `itens_pedido`. |
| `pedidos` → `log_status_pedido` | 1 : N | **nenhuma (proposital)** | O histórico deve sobreviver mesmo que o pedido seja apagado. |

## 3. Dicionário de dados

Todas as colunas das chaves primárias usam `AUTO_INCREMENT`.

### 3.1 categorias
| Coluna | Tipo | Nulo? | Chave | Descrição |
|---|---|---|---|---|
| `id_categoria` | `INT UNSIGNED` | Não | **PK** | Identificador da categoria |
| `nome` | `VARCHAR(80)` | Não | Único | Nome da categoria |

### 3.2 clientes
| Coluna | Tipo | Nulo? | Chave | Descrição |
|---|---|---|---|---|
| `id_cliente` | `INT UNSIGNED` | Não | **PK** | Identificador do cliente |
| `nome` | `VARCHAR(120)` | Não | | Nome completo |
| `email` | `VARCHAR(120)` | Não | Único | E-mail (não se repete entre clientes) |
| `telefone` | `VARCHAR(20)` | Sim | | Telefone de contato |
| `criado_em` | `DATETIME` | Não | | Data de cadastro (padrão: data/hora atual) |

### 3.3 produtos
| Coluna | Tipo | Nulo? | Chave | Descrição |
|---|---|---|---|---|
| `id_produto` | `INT UNSIGNED` | Não | **PK** | Identificador do produto |
| `id_categoria` | `INT UNSIGNED` | Não | **FK** → `categorias` | Categoria do produto |
| `nome` | `VARCHAR(120)` | Não | | Nome do produto |
| `preco` | `DECIMAL(10,2)` | Não | | Preço atual (`CHECK preco >= 0`) |
| `estoque` | `INT` | Não | | Quantidade em estoque, padrão 0 (`CHECK estoque >= 0`) |
| `ativo` | `TINYINT(1)` | Não | | 1 = à venda, 0 = desativado (padrão 1) |

### 3.4 pedidos
| Coluna | Tipo | Nulo? | Chave | Descrição |
|---|---|---|---|---|
| `id_pedido` | `INT UNSIGNED` | Não | **PK** | Identificador do pedido |
| `id_cliente` | `INT UNSIGNED` | Não | **FK** → `clientes` | Cliente que fez o pedido |
| `data_pedido` | `DATETIME` | Não | | Data/hora do pedido (padrão: atual) |
| `status` | `ENUM('ABERTO','PAGO','ENVIADO','CANCELADO')` | Não | | Situação do pedido (padrão `ABERTO`) |

### 3.5 itens_pedido
| Coluna | Tipo | Nulo? | Chave | Descrição |
|---|---|---|---|---|
| `id_item` | `INT UNSIGNED` | Não | **PK** | Identificador do item |
| `id_pedido` | `INT UNSIGNED` | Não | **FK** → `pedidos` | Pedido ao qual o item pertence |
| `id_produto` | `INT UNSIGNED` | Não | **FK** → `produtos` | Produto vendido |
| `quantidade` | `INT` | Não | | Quantidade vendida (`CHECK quantidade > 0`) |
| `preco_unitario` | `DECIMAL(10,2)` | Não | | Preço do produto **no momento da venda** |

Restrição adicional: `UNIQUE (id_pedido, id_produto)`, ou seja, um produto aparece uma única vez por pedido.

### 3.6 log_status_pedido
| Coluna | Tipo | Nulo? | Chave | Descrição |
|---|---|---|---|---|
| `id_log` | `BIGINT UNSIGNED` | Não | **PK** | Identificador do registro |
| `id_pedido` | `INT UNSIGNED` | Não | (índice, sem FK) | Pedido que mudou de status |
| `status_anterior` | `VARCHAR(20)` | Não | | Status antes da mudança |
| `status_novo` | `VARCHAR(20)` | Não | | Status depois da mudança |
| `alterado_em` | `DATETIME` | Não | | Data/hora da mudança (padrão: atual) |

Esta tabela é preenchida automaticamente pelo trigger `trg_pedidos_log_status`.

### 3.7 Escolha dos tipos de dados
- **Identificadores:** `INT UNSIGNED` (4 bilhões de valores, sem negativos). O log usa `BIGINT`, porque cresce mais rápido que as demais tabelas.
- **Dinheiro:** `DECIMAL(10,2)`, que é exato. `FLOAT` e `DOUBLE` acumulam erros de arredondamento.
- **Datas:** `DATETIME`, com data e hora.
- **Textos:** `VARCHAR` com tamanho limitado por coluna.
- **Status do pedido:** `ENUM`, porque o conjunto de valores é pequeno e fixo.

## 4. Processo de normalização

### 4.1 Ponto de partida: forma não normalizada (0FN)

Imagine que os pedidos fossem guardados numa única planilha. Cada linha seria um pedido com tudo junto, e os produtos se repetiriam em colunas:

```
PEDIDO(id_pedido, data_pedido, status,
       cliente_nome, cliente_email, cliente_telefone,
       produto1_nome, produto1_categoria, produto1_preco, produto1_qtd,
       produto2_nome, produto2_categoria, produto2_preco, produto2_qtd, ...)
```

Problemas: grupos de colunas repetidos, limite artificial de produtos por pedido, dados do cliente e do produto copiados em todo pedido, e risco de inconsistência (o mesmo cliente com e-mails diferentes em pedidos diferentes).

### 4.2 Primeira Forma Normal (1FN)

**Regra:** todos os valores são atômicos e não há grupos repetidos.

**Aplicação:** os grupos `produtoN_*` viram **linhas**: uma linha por produto em cada pedido. A chave passa a ser composta, `(id_pedido, id_produto)`.

```
PEDIDO_ITEM(id_pedido, id_produto, data_pedido, status,
            cliente_nome, cliente_email, cliente_telefone,
            produto_nome, categoria_nome, preco, quantidade)
            PK: (id_pedido, id_produto)
```

### 4.3 Segunda Forma Normal (2FN)

**Regra:** estar na 1FN e **nenhum atributo depender só de parte da chave composta** (sem dependência parcial).

**Dependências encontradas:**

| Dependência | Tipo |
|---|---|
| `id_pedido` → `data_pedido`, `status`, `cliente_nome`, `cliente_email`, `cliente_telefone` | parcial (depende só do pedido) |
| `id_produto` → `produto_nome`, `categoria_nome`, `preco` | parcial (depende só do produto) |
| `(id_pedido, id_produto)` → `quantidade` | total (correta) |

**Aplicação:** separar em três tabelas.

```
PEDIDO(id_pedido PK, data_pedido, status, cliente_nome, cliente_email, cliente_telefone)
PRODUTO(id_produto PK, produto_nome, categoria_nome, preco)
ITEM_PEDIDO(id_pedido, id_produto, quantidade)   PK: (id_pedido, id_produto)
```

### 4.4 Terceira Forma Normal (3FN)

**Regra:** estar na 2FN e **nenhum atributo não-chave depender de outro atributo não-chave** (sem dependência transitiva).

**Dependências transitivas encontradas:**

| Dependência transitiva | Solução |
|---|---|
| `id_pedido` → `cliente_email` → `cliente_nome`, `cliente_telefone` (os dados do cliente dependem do cliente, não do pedido) | nova tabela **clientes**; o pedido guarda só `id_cliente` (FK) |
| `id_produto` → `categoria_nome` (a categoria é uma entidade própria) | nova tabela **categorias**; o produto guarda só `id_categoria` (FK) |

### 4.5 Resultado final (3FN)

```
CATEGORIA(id_categoria PK, nome)
CLIENTE(id_cliente PK, nome, email, telefone, criado_em)
PRODUTO(id_produto PK, id_categoria FK, nome, preco, estoque, ativo)
PEDIDO(id_pedido PK, id_cliente FK, data_pedido, status)
ITEM_PEDIDO(id_item PK, id_pedido FK, id_produto FK, quantidade, preco_unitario)
LOG_STATUS_PEDIDO(id_log PK, id_pedido, status_anterior, status_novo, alterado_em)
```

### 4.6 Verificação tabela por tabela

| Tabela | 1FN | 2FN | 3FN |
|---|---|---|---|
| `categorias` | Valores atômicos | Chave simples, sem dependência parcial | Só `nome` além da chave |
| `clientes` | Um telefone por cliente, valores atômicos | Chave simples | Todos os atributos dependem só de `id_cliente`; `email` é uma chave candidata (único) |
| `produtos` | Valores atômicos | Chave simples | A categoria está em tabela própria; `preco`, `estoque` e `ativo` dependem só do produto |
| `pedidos` | Valores atômicos | Chave simples | Os dados do cliente estão em tabela própria; `data_pedido` e `status` dependem só do pedido |
| `itens_pedido` | Uma linha por produto no pedido | `quantidade` e `preco_unitario` dependem do par (pedido, produto) inteiro; a chave candidata `(id_pedido, id_produto)` é garantida por `UNIQUE` | Não há dependência entre `quantidade` e `preco_unitario` |
| `log_status_pedido` | Valores atômicos | Chave simples | Cada linha descreve apenas uma mudança |

### 4.7 Decisões de projeto que parecem quebrar a normalização, mas não quebram

1. **`itens_pedido.preco_unitario` repete o preço do produto.** Isso é proposital. O preço do item é um fato histórico: o valor praticado **naquele dia**. Se `produtos.preco` mudar, os pedidos antigos não podem mudar. Os dois atributos descrevem fatos diferentes, então não há redundância indevida.
2. **O valor total do pedido não é armazenado.** É um dado derivado, calculado por `vw_pedidos_detalhados` e pela função `fn_total_pedido`. Guardá-lo criaria redundância e risco de ficar desatualizado.
3. **`itens_pedido` usa `id_item` como chave primária** (chave substituta), com `UNIQUE (id_pedido, id_produto)` garantindo a chave natural. A tabela continua normalizada.
4. **`log_status_pedido` guarda o status como texto e não tem FK.** É uma tabela de auditoria: precisa preservar o que aconteceu, mesmo que o pedido seja apagado.

### 4.8 Limitações conhecidas

- Cada cliente tem **um telefone**. Para vários telefones, o correto seria uma tabela `telefones_cliente` (1 cliente : N telefones).
- O `status` do pedido é um `ENUM`. Se os status passarem a mudar com frequência, vale trocar por uma tabela de domínio `status_pedido`.
- O endereço de entrega não faz parte do modelo atual.

## 5. Como o modelo foi implementado

| Parte do modelo | Arquivo |
|---|---|
| Tabelas, PKs, FKs e restrições | `schema/01_tables.sql` |
| Views (consultas sobre o modelo) | `schema/02_views.sql` |
| Procedures, função e trigger | `schema/03_procedures.sql`, `schema/05_functions.sql`, `schema/06_triggers.sql` |
| Regras de negócio | [`docs/regras_de_negocio.md`](regras_de_negocio.md) |
