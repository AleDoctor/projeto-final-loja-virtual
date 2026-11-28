# Modelo Físico – loja_virtual

**Autor:** Alex Farias

O modelo físico é a tradução do [modelo lógico](modelo_logico.md) para a linguagem do SGBD escolhido: scripts `CREATE TABLE`, `ALTER TABLE`, constraints e índices. Este documento descreve a implementação real do banco, e todo o código mostrado aqui é lido diretamente dos arquivos do repositório.

## 1. Tecnologia utilizada

| Item | Escolha | Motivo |
|---|---|---|
| SGBD | **MySQL 8.0** (testado na 8.0.46) | Gratuito, muito usado e com suporte a `CHECK`, procedures, funções, triggers e views |
| Linguagem | SQL (DDL e DML) e SQL/PSM para rotinas armazenadas | Padrão do SGBD |
| Mecanismo de armazenamento | **InnoDB** | Único do MySQL com transações e chaves estrangeiras |
| Conjunto de caracteres | `utf8mb4` | Suporta acentos e qualquer caractere Unicode |
| Collation | `utf8mb4_unicode_ci` | Comparações sem diferenciar maiúsculas de minúsculas e acentos básicos |
| Ferramentas | MySQL Command Line Client, MySQL Workbench, Git/GitHub | Execução, consulta e versionamento |

O MySQL exige a versão **8.0.16 ou superior** para que as restrições `CHECK` sejam realmente aplicadas. Em versões anteriores elas são aceitas, mas ignoradas.

## 2. Scripts e ordem de execução

| Ordem | Arquivo | Conteúdo |
|---|---|---|
| 1 | `schema/00_database.sql` | `CREATE DATABASE` |
| 2 | `schema/01_tables.sql` | `CREATE TABLE`, chaves, índices e constraints |
| 3 | `schema/02_views.sql` | Views |
| 4 | `schema/03_procedures.sql` | Stored procedures |
| 5 | `schema/05_functions.sql` | Função |
| 6 | `schema/06_triggers.sql` | Trigger |
| 7 | `schema/07_indices_e_alteracoes.sql` | `ALTER TABLE`: índices extras e uma constraint |
| opcional | `schema/04_dados_exemplo.sql` | Dados de teste |

O arquivo `schema/schema_completo.sql` junta os passos 1 a 6 em um só. Para recriar o banco **do zero**:

```sql
DROP DATABASE IF EXISTS loja_virtual;
SOURCE schema/schema_completo.sql;
SOURCE schema/07_indices_e_alteracoes.sql;
SOURCE schema/04_dados_exemplo.sql;   -- opcional
```

## 3. Criação do banco

```sql
-- Criação do banco de dados
CREATE DATABASE IF NOT EXISTS loja_virtual
  DEFAULT CHARACTER SET utf8mb4
  DEFAULT COLLATE utf8mb4_unicode_ci;
```

## 4. Criação das tabelas (`CREATE TABLE`)

Script completo de `schema/01_tables.sql`:

```sql
-- Tabelas do banco loja_virtual
USE loja_virtual;

CREATE TABLE IF NOT EXISTS categorias (
  id_categoria INT UNSIGNED NOT NULL AUTO_INCREMENT,
  nome         VARCHAR(80)  NOT NULL,
  PRIMARY KEY (id_categoria),
  UNIQUE KEY uk_categorias_nome (nome)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS clientes (
  id_cliente INT UNSIGNED NOT NULL AUTO_INCREMENT,
  nome       VARCHAR(120) NOT NULL,
  email      VARCHAR(120) NOT NULL,
  telefone   VARCHAR(20)  NULL,
  criado_em  DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id_cliente),
  UNIQUE KEY uk_clientes_email (email)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS produtos (
  id_produto   INT UNSIGNED  NOT NULL AUTO_INCREMENT,
  id_categoria INT UNSIGNED  NOT NULL,
  nome         VARCHAR(120)  NOT NULL,
  preco        DECIMAL(10,2) NOT NULL,
  estoque      INT           NOT NULL DEFAULT 0,
  ativo        TINYINT(1)    NOT NULL DEFAULT 1,
  PRIMARY KEY (id_produto),
  KEY idx_produtos_categoria (id_categoria),
  CONSTRAINT fk_produtos_categoria FOREIGN KEY (id_categoria)
    REFERENCES categorias (id_categoria),
  CONSTRAINT ck_produtos_preco   CHECK (preco >= 0),
  CONSTRAINT ck_produtos_estoque CHECK (estoque >= 0)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS pedidos (
  id_pedido   INT UNSIGNED NOT NULL AUTO_INCREMENT,
  id_cliente  INT UNSIGNED NOT NULL,
  data_pedido DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
  status      ENUM('ABERTO','PAGO','ENVIADO','CANCELADO') NOT NULL DEFAULT 'ABERTO',
  PRIMARY KEY (id_pedido),
  KEY idx_pedidos_cliente (id_cliente),
  CONSTRAINT fk_pedidos_cliente FOREIGN KEY (id_cliente)
    REFERENCES clientes (id_cliente)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS itens_pedido (
  id_item        INT UNSIGNED  NOT NULL AUTO_INCREMENT,
  id_pedido      INT UNSIGNED  NOT NULL,
  id_produto     INT UNSIGNED  NOT NULL,
  quantidade     INT           NOT NULL,
  preco_unitario DECIMAL(10,2) NOT NULL,
  PRIMARY KEY (id_item),
  UNIQUE KEY uk_item_pedido_produto (id_pedido, id_produto),
  KEY idx_itens_produto (id_produto),
  CONSTRAINT fk_itens_pedido  FOREIGN KEY (id_pedido)
    REFERENCES pedidos (id_pedido) ON DELETE CASCADE,
  CONSTRAINT fk_itens_produto FOREIGN KEY (id_produto)
    REFERENCES produtos (id_produto),
  CONSTRAINT ck_itens_quantidade CHECK (quantidade > 0)
) ENGINE=InnoDB;

-- Histórico de mudanças de status dos pedidos (preenchida pelo trigger trg_pedidos_log_status).
-- Sem chave estrangeira de propósito: o histórico deve sobreviver mesmo que o pedido seja apagado.
CREATE TABLE IF NOT EXISTS log_status_pedido (
  id_log          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  id_pedido       INT UNSIGNED    NOT NULL,
  status_anterior VARCHAR(20)     NOT NULL,
  status_novo     VARCHAR(20)     NOT NULL,
  alterado_em     DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id_log),
  KEY idx_log_pedido (id_pedido)
) ENGINE=InnoDB;
```

### 4.1 Convenção de nomes

| Prefixo | Objeto | Exemplo |
|---|---|---|
| `pk` (implícito) | Chave primária | `PRIMARY` |
| `fk_` | Chave estrangeira | `fk_produtos_categoria` |
| `uk_` | Índice único | `uk_clientes_email` |
| `idx_` | Índice comum | `idx_produtos_categoria` |
| `ck_` | Restrição `CHECK` | `ck_produtos_preco` |
| `vw_`, `sp_`, `fn_`, `trg_` | View, procedure, função, trigger | `vw_estoque_baixo` |

Tabelas e colunas usam `snake_case` em português, sem acentos.

### 4.2 Constraints (restrições)

**Chaves primárias:** uma por tabela, `INT UNSIGNED AUTO_INCREMENT` (`BIGINT` no log).

**Chaves estrangeiras:**

| Constraint | Tabela.coluna | Referencia | Ao apagar o pai |
|---|---|---|---|
| `fk_produtos_categoria` | `produtos.id_categoria` | `categorias.id_categoria` | `RESTRICT` (padrão): impede apagar categoria com produtos |
| `fk_pedidos_cliente` | `pedidos.id_cliente` | `clientes.id_cliente` | `RESTRICT`: impede apagar cliente com pedidos |
| `fk_itens_pedido` | `itens_pedido.id_pedido` | `pedidos.id_pedido` | **`CASCADE`**: apagar o pedido apaga os itens |
| `fk_itens_produto` | `itens_pedido.id_produto` | `produtos.id_produto` | `RESTRICT`: impede apagar produto já vendido |

**Restrições `CHECK`:**

| Constraint | Tabela | Regra |
|---|---|---|
| `ck_produtos_preco` | `produtos` | `preco >= 0` |
| `ck_produtos_estoque` | `produtos` | `estoque >= 0` |
| `ck_itens_quantidade` | `itens_pedido` | `quantidade > 0` |
| `ck_clientes_email` | `clientes` | formato básico de e-mail (adicionada por `ALTER TABLE`, ver seção 5) |

**Outras restrições:** `NOT NULL` em todas as colunas obrigatórias; valores padrão (`DEFAULT CURRENT_TIMESTAMP` nas datas, `DEFAULT 'ABERTO'` no status, `DEFAULT 0` no estoque, `DEFAULT 1` em `ativo`); `ENUM` restringindo os status.

### 4.3 Índices criados junto com as tabelas

| Índice | Tabela | Colunas | Tipo | Finalidade |
|---|---|---|---|---|
| `PRIMARY` | todas | chave primária | Único | Identificação das linhas |
| `uk_categorias_nome` | `categorias` | `nome` | Único | Impede categorias repetidas |
| `uk_clientes_email` | `clientes` | `email` | Único | Impede e-mail repetido |
| `idx_produtos_categoria` | `produtos` | `id_categoria` | Comum | Apoia a FK e as junções com categorias |
| `idx_pedidos_cliente` | `pedidos` | `id_cliente` | Comum | Apoia a FK e a busca dos pedidos de um cliente |
| `uk_item_pedido_produto` | `itens_pedido` | `id_pedido`, `id_produto` | Único | Um produto por pedido; apoia a FK de `id_pedido` |
| `idx_itens_produto` | `itens_pedido` | `id_produto` | Comum | Apoia a FK e as vendas por produto |
| `idx_log_pedido` | `log_status_pedido` | `id_pedido` | Comum | Busca do histórico de um pedido (substituído na seção 5) |

O InnoDB exige um índice em toda coluna de chave estrangeira, e por isso eles aparecem declarados de forma explícita.

## 5. Alterações com `ALTER TABLE`

O arquivo `schema/07_indices_e_alteracoes.sql` evolui a estrutura depois da criação inicial, no formato de uma migração:

```sql
-- Alterações do modelo físico (ALTER TABLE): índices de desempenho e uma constraint extra.
-- Executar UMA vez, depois de schema_completo.sql (e, se quiser, dos dados de exemplo).
-- Rodar de novo gera o erro "Duplicate key name", que é inofensivo.
USE loja_virtual;

-- 1) Apoia a view vw_estoque_baixo (WHERE ativo = 1 AND estoque <= 5):
--    igualdade em "ativo" primeiro, faixa em "estoque" depois.
ALTER TABLE produtos
  ADD INDEX idx_produtos_ativo_estoque (ativo, estoque);

-- 2) Busca de clientes pelo nome.
ALTER TABLE clientes
  ADD INDEX idx_clientes_nome (nome);

-- 3) Listagem de pedidos por status em ordem de data (ex.: pedidos ABERTOS mais antigos).
ALTER TABLE pedidos
  ADD INDEX idx_pedidos_status_data (status, data_pedido);

-- 4) Histórico de um pedido em ordem cronológica.
--    O índice composto atende também as buscas só por id_pedido,
--    então o índice simples anterior passa a ser redundante e é removido na mesma instrução.
ALTER TABLE log_status_pedido
  DROP INDEX idx_log_pedido,
  ADD INDEX idx_log_pedido_data (id_pedido, alterado_em);

-- 5) Validação do formato básico do e-mail (algo@dominio.ext).
--    Exige que as linhas já existentes estejam de acordo.
ALTER TABLE clientes
  ADD CONSTRAINT ck_clientes_email CHECK (email LIKE '%_@_%._%');

-- ---------------------------------------------------------------
-- Reversão (desfazer as alterações acima):
--   ALTER TABLE produtos DROP INDEX idx_produtos_ativo_estoque;
--   ALTER TABLE clientes DROP INDEX idx_clientes_nome;
--   ALTER TABLE pedidos DROP INDEX idx_pedidos_status_data;
--   ALTER TABLE log_status_pedido DROP INDEX idx_log_pedido_data, ADD INDEX idx_log_pedido (id_pedido);
--   ALTER TABLE clientes DROP CHECK ck_clientes_email;
-- ---------------------------------------------------------------
```

### 5.1 Índices e constraint adicionados

| Alteração | Objetivo |
|---|---|
| `idx_produtos_ativo_estoque (ativo, estoque)` | Atende a `vw_estoque_baixo`: igualdade em `ativo` e faixa em `estoque` |
| `idx_clientes_nome (nome)` | Busca de clientes por nome |
| `idx_pedidos_status_data (status, data_pedido)` | Listar pedidos por status em ordem de data |
| `idx_log_pedido_data (id_pedido, alterado_em)` | Histórico de um pedido em ordem cronológica; substitui `idx_log_pedido`, que ficaria redundante |
| `ck_clientes_email` | Garante o formato básico do e-mail |

A ordem das colunas nos índices compostos importa: o MySQL usa a coluna da esquerda primeiro, então a coluna testada por igualdade vem antes da testada por faixa.

**Observação:** em tabelas com poucas linhas, o otimizador pode preferir ler a tabela inteira em vez de usar o índice. O ganho aparece com volume de dados.

## 6. Objetos programáveis

As views, procedures, função e trigger fazem parte do modelo físico e estão documentados em [objetos_programaveis.md](objetos_programaveis.md). As regras que eles implementam estão em [regras_de_negocio.md](regras_de_negocio.md).

## 7. Como verificar a estrutura criada

```sql
USE loja_virtual;

SHOW FULL TABLES;                                  -- tabelas e views
SHOW CREATE TABLE itens_pedido;                    -- DDL real de uma tabela
SHOW INDEX FROM pedidos;                           -- índices de uma tabela

-- todas as constraints do banco
SELECT TABLE_NAME, CONSTRAINT_NAME, CONSTRAINT_TYPE
FROM information_schema.TABLE_CONSTRAINTS
WHERE TABLE_SCHEMA = 'loja_virtual'
ORDER BY TABLE_NAME, CONSTRAINT_TYPE;

-- todos os índices do banco
SELECT TABLE_NAME, INDEX_NAME, GROUP_CONCAT(COLUMN_NAME ORDER BY SEQ_IN_INDEX) AS colunas, NON_UNIQUE
FROM information_schema.STATISTICS
WHERE TABLE_SCHEMA = 'loja_virtual'
GROUP BY TABLE_NAME, INDEX_NAME, NON_UNIQUE
ORDER BY TABLE_NAME, INDEX_NAME;
```

Teste das restrições (cada comando abaixo deve **falhar**):

```sql
INSERT INTO clientes (nome, email) VALUES ('Teste', 'email-invalido');   -- ck_clientes_email
INSERT INTO produtos (id_categoria, nome, preco, estoque) VALUES (1, 'X', -5, 1);   -- ck_produtos_preco
INSERT INTO produtos (id_categoria, nome, preco, estoque) VALUES (999, 'X', 5, 1);  -- fk_produtos_categoria
INSERT INTO clientes (nome, email) VALUES ('Outra Ana', 'ana@email.com');           -- uk_clientes_email
```

## 8. Equivalência em outras tecnologias SQL

A estrutura foi escrita para MySQL. Para portar para **PostgreSQL**, estas são as principais diferenças:

| MySQL | PostgreSQL |
|---|---|
| `INT UNSIGNED AUTO_INCREMENT` | `INTEGER GENERATED ALWAYS AS IDENTITY` (ou `BIGINT` para evitar negativos) |
| `TINYINT(1)` | `BOOLEAN` |
| `DATETIME` | `TIMESTAMP` |
| `ENUM('A','B')` | `CREATE TYPE ... AS ENUM` ou `VARCHAR` com `CHECK` |
| `ENGINE=InnoDB` | não existe (um único mecanismo) |
| `KEY idx (col)` dentro do `CREATE TABLE` | `CREATE INDEX idx ON tabela (col);` separado |
| `DROP INDEX` dentro do `ALTER TABLE` | `DROP INDEX nome;` separado |
| `DELIMITER $$` + `CREATE PROCEDURE` | `CREATE FUNCTION ... LANGUAGE plpgsql` ou `CREATE PROCEDURE` com `$$` |
| `SIGNAL SQLSTATE '45000'` | `RAISE EXCEPTION` |
| Trigger com corpo direto | Trigger chama uma função `RETURNS TRIGGER` |

## 9. Decisões de projeto físico

1. **`INT UNSIGNED`** nos identificadores: dobra a faixa positiva e deixa claro que não há valores negativos.
2. **`DECIMAL(10,2)`** para valores monetários, que evita erros de arredondamento do `FLOAT`.
3. **`ON DELETE CASCADE` só em `itens_pedido.id_pedido`**: itens não têm sentido sem o pedido. As demais chaves usam `RESTRICT`, para não apagar dados importantes por acidente.
4. **`log_status_pedido` sem chave estrangeira**: o histórico precisa sobreviver à exclusão do pedido.
5. **Constraints com nome explícito**: facilita ler mensagens de erro e alterar ou remover a regra depois.
6. **Índices só onde há consulta que os usa**: cada índice acelera leituras, mas deixa as escritas um pouco mais lentas e ocupa espaço.
