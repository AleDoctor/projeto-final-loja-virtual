# Modelo Conceitual – loja_virtual

**Autor:** Alex Farias

Este documento apresenta as etapas de desenvolvimento do sistema e o **Modelo Conceitual (MER)**: as entidades do negócio, seus atributos principais e como elas se relacionam, sem detalhes técnicos de banco de dados.

## 1. Tema e cenário

**Tema:** loja virtual.

**Cenário:** uma loja vende produtos de diferentes categorias (por exemplo eletrônicos, livros e papelaria). Os clientes se cadastram e fazem **pedidos**. Cada pedido pode ter vários produtos, em quantidades diferentes. A loja controla o **estoque** de cada produto e acompanha a **situação** de cada pedido (aberto, pago, enviado ou cancelado).

**Problemas que o sistema resolve:**
- saber quanto foi vendido, por dia e por categoria;
- impedir a venda de produtos sem estoque;
- avisar quais produtos precisam ser repostos;
- manter o histórico de cada pedido, inclusive o preço praticado na data da venda;
- registrar quando e como a situação de um pedido mudou.

**Fora do escopo:** pagamento (meios e operadoras), entrega (endereços e transportadoras), fornecedores, usuários e permissões do sistema.

## 2. Visão geral das etapas de desenvolvimento

O projeto seguiu três frentes, que se complementam:

| Frente | O que faz | Etapas | Documento ou arquivo |
|---|---|---|---|
| **Modelagem e estrutura visual** | Representa os dados de forma visual, do mais abstrato ao mais técnico | 1. Modelo conceitual (MER) | este documento |
| | | 2. Modelo lógico e normalização | [modelo_logico.md](modelo_logico.md) |
| | | 3. Modelo físico (CREATE/ALTER TABLE, índices) | [modelo_fisico.md](modelo_fisico.md) |
| **Regras de negócio e semântica** | Define o significado dos dados e o que é permitido | 4. Regras de negócio | [regras_de_negocio.md](regras_de_negocio.md) |
| | | 5. Objetos programáveis (views, procedures, função, trigger) | [objetos_programaveis.md](objetos_programaveis.md) |
| **Arquitetura e operação** | Coloca o banco para funcionar e o mantém | 6. Scripts SQL, versionamento e operação | pasta `schema/`, repositório Git |

Ordem de construção: **cenário → conceitual → lógico → físico → regras e rotinas → versionamento**. Cada etapa parte do resultado da anterior.

## 3. Modelo Conceitual (MER)

### 3.1 Diagrama

Retângulos são **entidades** (com seus atributos), losangos são **relacionamentos**, e os pares `(mín,máx)` indicam a cardinalidade de cada lado.

```mermaid
flowchart LR
    CATEGORIA["<b>CATEGORIA</b><br/>nome"]
    PRODUTO["<b>PRODUTO</b><br/>nome<br/>preço<br/>estoque<br/>ativo"]
    CLIENTE["<b>CLIENTE</b><br/>nome<br/>e-mail<br/>telefone<br/>data de cadastro"]
    PEDIDO["<b>PEDIDO</b><br/>data<br/>situação<br/>valor total (derivado)"]
    HIST["<b>HISTÓRICO DE SITUAÇÃO</b><br/>situação anterior<br/>situação nova<br/>data da mudança"]

    R1{"classifica"}
    R2{"realiza"}
    R3{"contém<br/>quantidade<br/>preço praticado"}
    R4{"registra"}

    CATEGORIA ---|"(0,N)"| R1 ---|"(1,1)"| PRODUTO
    CLIENTE ---|"(0,N)"| R2 ---|"(1,1)"| PEDIDO
    PEDIDO ---|"(0,N)"| R3 ---|"(0,N)"| PRODUTO
    PEDIDO ---|"(0,N)"| R4 ---|"(1,1)"| HIST
```

### 3.2 Entidades e atributos

Toda entidade tem um **identificador** (um código que a distingue das demais).

| Entidade | Descrição | Atributos principais |
|---|---|---|
| **CATEGORIA** | Grupo ao qual um produto pertence | código (identificador), nome |
| **CLIENTE** | Pessoa que compra na loja | código (identificador), nome, e-mail, telefone, data de cadastro |
| **PRODUTO** | Item à venda | código (identificador), nome, preço, estoque, ativo (se está à venda) |
| **PEDIDO** | Compra feita por um cliente | código (identificador), data, situação, valor total |
| **HISTÓRICO DE SITUAÇÃO** | Registro de cada mudança de situação de um pedido | código (identificador), situação anterior, situação nova, data da mudança |

**Atributo derivado:** o *valor total* do pedido não é guardado, é **calculado** a partir dos itens (quantidade × preço praticado).

**Atributos do relacionamento:** *quantidade* e *preço praticado* pertencem ao relacionamento **contém**, e não ao pedido nem ao produto: só existem para um par (pedido, produto). O preço praticado é o valor do produto **no dia da venda**.

### 3.3 Relacionamentos e cardinalidades

| Relacionamento | Lado A | Lado B | Tipo | Leitura |
|---|---|---|---|---|
| **classifica** | CATEGORIA (0,N) | PRODUTO (1,1) | **1:N** | Uma categoria classifica nenhum ou vários produtos. Cada produto tem **uma e somente uma** categoria. |
| **realiza** | CLIENTE (0,N) | PEDIDO (1,1) | **1:N** | Um cliente realiza nenhum ou vários pedidos. Cada pedido é de **um único** cliente. |
| **contém** | PEDIDO (0,N) | PRODUTO (0,N) | **N:N** | Um pedido contém vários produtos (ou nenhum, enquanto está sendo montado). Um produto pode estar em vários pedidos (ou em nenhum, se nunca foi vendido). |
| **registra** | PEDIDO (0,N) | HISTÓRICO (1,1) | **1:N** | Um pedido tem nenhum ou vários registros de mudança de situação. Cada registro pertence a **um** pedido. |

**Como ler `(mín,máx)`:** o primeiro número é a participação mínima (0 = opcional, 1 = obrigatória) e o segundo, a máxima (1 = no máximo um, N = muitos). Ele fica ao lado da entidade que participa.

### 3.4 Sobre os tipos de cardinalidade

| Tipo | Aparece neste modelo? | Onde |
|---|---|---|
| **1:N** (um para muitos) | Sim, três vezes | classifica, realiza, registra |
| **N:N** (muitos para muitos) | Sim, uma vez | contém (pedido ↔ produto) |
| **1:1** (um para um) | **Não** | O cenário não tem nenhuma relação em que os dois lados sejam únicos. |

Um exemplo de 1:1 que poderia surgir em uma evolução do sistema: **PEDIDO – PAGAMENTO**, se cada pedido tivesse exatamente um pagamento. Ficou fora do escopo.

## 4. Do conceitual para o lógico

O modelo conceitual não tem tabelas, tipos nem chaves estrangeiras. Ele é traduzido para o [modelo lógico](modelo_logico.md) com estas regras:

| No conceitual | No lógico (tabelas) |
|---|---|
| Cada **entidade** | Uma **tabela** (`categorias`, `clientes`, `produtos`, `pedidos`, `log_status_pedido`) |
| Cada **atributo** | Uma **coluna**, agora com tipo de dado |
| O **identificador** | **Chave primária** (PK) |
| Relacionamento **1:N** | **Chave estrangeira** (FK) no lado "N" (ex.: `produtos.id_categoria`) |
| Relacionamento **N:N** | Uma **tabela associativa** (`itens_pedido`), com as FKs para os dois lados e os atributos do relacionamento (`quantidade`, `preco_unitario`) |
| Atributo **derivado** | Não vira coluna: é calculado pela view `vw_pedidos_detalhados` e pela função `fn_total_pedido` |

## 5. Semântica: glossário do negócio

| Termo | Significado no sistema |
|---|---|
| **Cliente** | Pessoa cadastrada, identificada de forma única pelo e-mail |
| **Produto** | Item vendido pela loja, com preço e quantidade em estoque |
| **Categoria** | Agrupamento de produtos (ex.: Livros) |
| **Pedido** | Compra de um cliente, composta por itens |
| **Item do pedido** | Um produto, com a quantidade e o preço da venda, dentro de um pedido |
| **Situação (status)** | Estado do pedido: aberto, pago, enviado ou cancelado |
| **Estoque** | Quantidade disponível de um produto; diminui na venda e volta no cancelamento |
| **Estoque baixo** | Produto ativo com 5 unidades ou menos |
| **Preço praticado** | Preço do produto na data da venda, que não muda depois |
| **Histórico de situação** | Registro automático de cada mudança de situação de um pedido |

As regras completas estão em [regras_de_negocio.md](regras_de_negocio.md).

## 6. Arquitetura e operação

### 6.1 Arquitetura

```mermaid
flowchart LR
    A["Scripts SQL<br/>(pasta schema/)"] -->|"source"| B[("MySQL 8.0<br/>banco loja_virtual")]
    B --- C["Tabelas e restrições"]
    B --- D["Views"]
    B --- E["Procedures, função e trigger"]
    A <-->|"git push / pull"| F["Repositório GitHub"]
    G["Usuário<br/>(Command Line ou Workbench)"] -->|"consultas e CALL"| B
```

- **Camada de dados:** MySQL 8.0 com o banco `loja_virtual`, que concentra as regras de negócio (restrições, procedures e trigger).
- **Acesso:** por SQL, usando o MySQL Command Line Client ou o MySQL Workbench. O projeto **não inclui uma aplicação**; uma aplicação futura chamaria as procedures e consultaria as views.
- **Código-fonte:** scripts `.sql` versionados em Git e publicados no GitHub.

### 6.2 Operação

| Atividade | Como é feita |
|---|---|
| Criar o banco | `source schema/schema_completo.sql` e depois `source schema/07_indices_e_alteracoes.sql` |
| Carregar dados de teste | `source schema/04_dados_exemplo.sql` |
| Registrar uma venda | `CALL sp_adicionar_item(pedido, produto, quantidade)` |
| Mudar a situação de um pedido | `CALL sp_atualizar_status(pedido, 'PAGO')` |
| Consultar vendas e estoque | Views e `CALL sp_relatorio_vendas(início, fim)` |
| Auditar mudanças | `SELECT * FROM log_status_pedido` |
| Exportar a estrutura | `exportar_estrutura.sh` (usa o `mysqldump`) |
| Versionar | `git add`, `git commit`, `git push` |

## 7. Limitações e evoluções possíveis

- Não há **endereço de entrega**, **pagamento** nem **fornecedores** (fora do escopo).
- Cada cliente tem **um telefone**. Vários telefones exigiriam uma nova entidade.
- A situação do pedido não obriga uma ordem (aberto → pago → enviado).
- Uma evolução natural seria a entidade **PAGAMENTO**, que traria a relação **1:1** com o pedido.
