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
