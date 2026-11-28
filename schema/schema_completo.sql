-- Criação do banco de dados
CREATE DATABASE IF NOT EXISTS loja_virtual
  DEFAULT CHARACTER SET utf8mb4
  DEFAULT COLLATE utf8mb4_unicode_ci;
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
-- Views do banco loja_virtual
USE loja_virtual;

-- Pedidos com nome do cliente e valor total
CREATE OR REPLACE VIEW vw_pedidos_detalhados AS
SELECT p.id_pedido,
       p.data_pedido,
       p.status,
       c.id_cliente,
       c.nome  AS cliente,
       c.email AS email_cliente,
       COALESCE(SUM(i.quantidade * i.preco_unitario), 0) AS valor_total
FROM pedidos p
JOIN clientes c ON c.id_cliente = p.id_cliente
LEFT JOIN itens_pedido i ON i.id_pedido = p.id_pedido
GROUP BY p.id_pedido, p.data_pedido, p.status, c.id_cliente, c.nome, c.email;

-- Produtos ativos com estoque baixo (5 unidades ou menos)
CREATE OR REPLACE VIEW vw_estoque_baixo AS
SELECT pr.id_produto,
       pr.nome AS produto,
       ca.nome AS categoria,
       pr.estoque
FROM produtos pr
JOIN categorias ca ON ca.id_categoria = pr.id_categoria
WHERE pr.ativo = 1
  AND pr.estoque <= 5;

-- Faturamento por categoria (ignora pedidos cancelados)
CREATE OR REPLACE VIEW vw_vendas_por_categoria AS
SELECT ca.id_categoria,
       ca.nome AS categoria,
       SUM(i.quantidade) AS unidades_vendidas,
       SUM(i.quantidade * i.preco_unitario) AS faturamento
FROM itens_pedido i
JOIN pedidos p     ON p.id_pedido = i.id_pedido
JOIN produtos pr   ON pr.id_produto = i.id_produto
JOIN categorias ca ON ca.id_categoria = pr.id_categoria
WHERE p.status <> 'CANCELADO'
GROUP BY ca.id_categoria, ca.nome;
-- Procedures do banco loja_virtual
USE loja_virtual;

DROP PROCEDURE IF EXISTS sp_adicionar_item;
DROP PROCEDURE IF EXISTS sp_atualizar_status;
DROP PROCEDURE IF EXISTS sp_relatorio_vendas;

DELIMITER $$

-- Adiciona um produto a um pedido aberto e baixa o estoque
CREATE PROCEDURE sp_adicionar_item(
  IN p_id_pedido  INT UNSIGNED,
  IN p_id_produto INT UNSIGNED,
  IN p_quantidade INT
)
BEGIN
  DECLARE v_estoque INT;
  DECLARE v_preco   DECIMAL(10,2);
  DECLARE v_status  VARCHAR(20);

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  IF p_quantidade <= 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Quantidade deve ser maior que zero';
  END IF;

  START TRANSACTION;

  SELECT status INTO v_status FROM pedidos WHERE id_pedido = p_id_pedido FOR UPDATE;
  IF v_status IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Pedido não encontrado';
  END IF;
  IF v_status <> 'ABERTO' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Só é possível alterar pedidos ABERTOS';
  END IF;

  SELECT estoque, preco INTO v_estoque, v_preco
  FROM produtos WHERE id_produto = p_id_produto AND ativo = 1 FOR UPDATE;
  IF v_estoque IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Produto não encontrado ou inativo';
  END IF;
  IF v_estoque < p_quantidade THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Estoque insuficiente';
  END IF;

  INSERT INTO itens_pedido (id_pedido, id_produto, quantidade, preco_unitario)
  VALUES (p_id_pedido, p_id_produto, p_quantidade, v_preco)
  ON DUPLICATE KEY UPDATE quantidade = quantidade + VALUES(quantidade);

  UPDATE produtos SET estoque = estoque - p_quantidade WHERE id_produto = p_id_produto;

  COMMIT;
END$$

-- Atualiza o status do pedido; se cancelar, devolve os itens ao estoque
CREATE PROCEDURE sp_atualizar_status(
  IN p_id_pedido INT UNSIGNED,
  IN p_novo_status VARCHAR(20)
)
BEGIN
  DECLARE v_status_atual VARCHAR(20);

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  IF p_novo_status NOT IN ('ABERTO','PAGO','ENVIADO','CANCELADO') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Status inválido';
  END IF;

  START TRANSACTION;

  SELECT status INTO v_status_atual FROM pedidos WHERE id_pedido = p_id_pedido FOR UPDATE;
  IF v_status_atual IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Pedido não encontrado';
  END IF;
  IF v_status_atual = 'CANCELADO' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Pedido cancelado não pode ser alterado';
  END IF;

  IF p_novo_status = 'CANCELADO' THEN
    UPDATE produtos pr
    JOIN itens_pedido i ON i.id_produto = pr.id_produto
    SET pr.estoque = pr.estoque + i.quantidade
    WHERE i.id_pedido = p_id_pedido;
  END IF;

  UPDATE pedidos SET status = p_novo_status WHERE id_pedido = p_id_pedido;

  COMMIT;
END$$

-- Relatório de vendas por dia em um período
CREATE PROCEDURE sp_relatorio_vendas(
  IN p_inicio DATE,
  IN p_fim    DATE
)
BEGIN
  SELECT DATE(p.data_pedido) AS dia,
         COUNT(DISTINCT p.id_pedido) AS pedidos,
         SUM(i.quantidade * i.preco_unitario) AS faturamento
  FROM pedidos p
  JOIN itens_pedido i ON i.id_pedido = p.id_pedido
  WHERE p.status <> 'CANCELADO'
    AND DATE(p.data_pedido) BETWEEN p_inicio AND p_fim
  GROUP BY DATE(p.data_pedido)
  ORDER BY dia;
END$$

DELIMITER ;
-- Funções do banco loja_virtual
USE loja_virtual;

DROP FUNCTION IF EXISTS fn_total_pedido;

DELIMITER $$

-- Retorna o valor total de um pedido (soma de quantidade x preço unitário).
-- Retorna 0 se o pedido não tiver itens ou não existir.
CREATE FUNCTION fn_total_pedido(p_id_pedido INT UNSIGNED)
RETURNS DECIMAL(10,2)
READS SQL DATA
BEGIN
  DECLARE v_total DECIMAL(10,2);

  SELECT COALESCE(SUM(quantidade * preco_unitario), 0)
    INTO v_total
    FROM itens_pedido
   WHERE id_pedido = p_id_pedido;

  RETURN v_total;
END$$

DELIMITER ;
-- Triggers do banco loja_virtual
USE loja_virtual;

DROP TRIGGER IF EXISTS trg_pedidos_log_status;

DELIMITER $$

-- Registra no histórico toda mudança de status de um pedido
CREATE TRIGGER trg_pedidos_log_status
AFTER UPDATE ON pedidos
FOR EACH ROW
BEGIN
  IF NOT (OLD.status <=> NEW.status) THEN
    INSERT INTO log_status_pedido (id_pedido, status_anterior, status_novo)
    VALUES (OLD.id_pedido, OLD.status, NEW.status);
  END IF;
END$$

DELIMITER ;
